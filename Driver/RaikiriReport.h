// Report translation for the ROG Raikiri II. Pure constexpr functions with no OS dependencies:
// the driver uses them and Tests/report_test.cpp checks them at compile time, without a device.
//
// The controller speaks the Xbox 360 wire protocol (XInput). The driver publishes it as an
// "Xbox Wireless Controller" over Bluetooth LE (045E:0B13), the identity macOS's GameController
// framework accepts from a third-party driver, so every input report is translated one way and
// every rumble report the other way.

#ifndef RaikiriReport_h
#define RaikiriReport_h

#include <array>
#include <cstddef>
#include <cstdint>
#include <optional>
#include <span>

namespace raikiri {

// XInput input report, 20 bytes:
//   [0] 0x00 message type   [1] 0x14 length
//   [2] bit0 D-pad up, 1 down, 2 left, 3 right, 4 Start, 5 Back, 6 left stick click, 7 right stick click
//   [3] bit0 LB, 1 RB, 2 Guide, 4 A, 5 B, 6 X, 7 Y
//   [4] LT  [5] RT            0..255
//   [6..13] LX LY RX RY       int16 LE, up and right are positive
inline constexpr std::size_t kXInputReportSize = 20;

// An XInput input report with everything released and both sticks centred.
inline constexpr std::array<std::uint8_t, kXInputReportSize> kIdleXInputReport = {0x00, 0x14};

// Xbox Wireless Controller (Bluetooth LE) input report, 17 bytes with the report ID:
//   [0] 0x01 report ID
//   [1..8] LX LY RX RY        uint16 LE, 0 is left / up, 0x8000 is the centre
//   [9..10] LT  [11..12] RT   uint16 LE, 0..1023
//   [13] hat: 0 released, 1 up, then clockwise to 8 up-left
//   [14] bit0 A, 1 B, 3 X, 4 Y, 6 LB, 7 RB
//   [15] bit2 View (Back), 3 Menu (Start), 4 Xbox (Guide), 5 left stick click, 6 right stick click
//   [16] bit0 Share
inline constexpr std::size_t kXboxReportSize = 17;
inline constexpr std::uint8_t kXboxReportID = 0x01;
using XboxReport = std::array<std::uint8_t, kXboxReportSize>;

// Translates one XInput input report into an Xbox Wireless Controller report.
// Returns nothing if `in` is not an XInput input report.
[[nodiscard]] constexpr std::optional<XboxReport> xinputToXbox(std::span<const std::uint8_t> in) noexcept
{
    if (in.size() < kXInputReportSize || in[0] != 0x00 || in[1] != 0x14) {
        return std::nullopt;
    }

    XboxReport out{};
    out[0] = kXboxReportID;

    const auto put16 = [&out](std::size_t at, int value) {
        out[at] = static_cast<std::uint8_t>(value & 0xff);
        out[at + 1] = static_cast<std::uint8_t>((value >> 8) & 0xff);
    };
    const auto s16 = [in](std::size_t at) -> int { return static_cast<std::int16_t>(in[at] | (in[at + 1] << 8)); };
    const auto bit = [in](std::size_t byte, int n) -> unsigned { return (in[byte] >> n) & 1U; };

    // Sticks: int16 -> uint16. X keeps its direction; Y flips because XInput counts up as
    // positive and the Xbox report counts down. The flipped centre lands on 0x7fff, one step
    // off 0x8000, which is far inside any dead zone.
    put16(1, s16(6) + 32768);
    put16(3, 32767 - s16(8));
    put16(5, s16(10) + 32768);
    put16(7, 32767 - s16(12));

    // Triggers: 0..255 -> 0..1023 by repeating the top bits, so 0 stays 0 and 255 becomes 1023.
    put16(9, (in[4] << 2) | (in[4] >> 6));
    put16(11, (in[5] << 2) | (in[5] >> 6));

    // D-pad bits -> hat. Opposite directions pressed together cancel out.
    constexpr std::array<std::array<std::uint8_t, 3>, 3> hat = {{
        {8, 1, 2}, // up
        {7, 0, 3}, // middle
        {6, 5, 4}, // down
    }};
    const std::size_t row = 1 + bit(2, 1) - bit(2, 0);
    const std::size_t column = 1 + bit(2, 3) - bit(2, 2);
    out[13] = hat[row][column];

    // A, B, X, Y, LB, RB.
    out[14] = static_cast<std::uint8_t>(bit(3, 4) | (bit(3, 5) << 1) | (bit(3, 6) << 3) | (bit(3, 7) << 4) |
                                        (bit(3, 0) << 6) | (bit(3, 1) << 7));
    // Back, Start, Guide, left stick click, right stick click.
    out[15] = static_cast<std::uint8_t>((bit(2, 5) << 2) | (bit(2, 4) << 3) | (bit(3, 2) << 4) | (bit(2, 6) << 5) |
                                        (bit(2, 7) << 6));
    return out;
}

// Xbox Wireless Controller (Bluetooth LE) rumble output report, 9 bytes with the report ID:
//   [0] 0x03 report ID
//   [1] motors the report switches on: bit0 right (weak), 1 left (strong), 2 right trigger, 3 left trigger
//   [2] left trigger  [3] right trigger  [4] left  [5] right     strength, 0..100
//   [6] time to run  [7] pause before a repeat                    in units of 10 ms
//   [8] number of repeats
inline constexpr std::size_t kXboxRumbleSize = 9;
inline constexpr std::uint8_t kXboxRumbleID = 0x03;

// XInput rumble command, 8 bytes:
//   [0] 0x00 message type   [1] 0x08 length   [3] left (strong) motor   [4] right (weak) motor, 0..255
using XInputRumble = std::array<std::uint8_t, 8>;
inline constexpr XInputRumble kXInputRumbleOff = {0x00, 0x08};

struct Rumble {
    XInputRumble command;     // what to send to the controller
    std::uint32_t durationMs; // after this long the motors must be switched off; 0 if they are off
};

// Translates one Xbox Wireless Controller rumble report into an XInput rumble command.
// Returns nothing if `in` is not a rumble report. The trigger motors have no XInput counterpart
// and are dropped.
// ponytail: repeats run back to back, without the pause between them. Split the run into
// separate on and off periods if an app turns out to rely on pulsed rumble.
[[nodiscard]] constexpr std::optional<Rumble> xboxRumbleToXInput(std::span<const std::uint8_t> in) noexcept
{
    if (in.size() < kXboxRumbleSize || in[0] != kXboxRumbleID) {
        return std::nullopt;
    }
    const std::uint32_t durationMs = 10U * ((in[6] * (in[8] + 1U)) + (in[7] * in[8]));
    const auto motor = [in, durationMs](std::size_t at, unsigned enable) {
        const unsigned percent = durationMs != 0 && (in[1] & enable) != 0 ? in[at] : 0;
        return static_cast<std::uint8_t>((percent < 100 ? percent : 100) * 255 / 100);
    };
    Rumble out{.command = kXInputRumbleOff, .durationMs = 0};
    out.command[3] = motor(4, 0x02);
    out.command[4] = motor(5, 0x01);
    if (out.command != kXInputRumbleOff) {
        out.durationMs = durationMs;
    }
    return out;
}

} // namespace raikiri

#endif /* RaikiriReport_h */
