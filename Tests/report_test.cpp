// Tests for Driver/RaikiriReport.h. Run with `make test`; needs no device.
//
// The translation is constexpr, so every check is a static_assert: a wrong mapping does not
// compile, and the compiler prints the failed condition.

#include <cstdio>

#include "../Driver/RaikiriReport.h"

namespace {

using raikiri::kIdleXInputReport;
using raikiri::kXInputReportSize;
using raikiri::XboxReport;
using XInputReport = std::array<std::uint8_t, kXInputReportSize>;

// Fails to compile if the report is rejected.
constexpr XboxReport translate(const XInputReport &in)
{
    return *raikiri::xinputToXbox(in); // NOLINT(bugprone-unchecked-optional-access): that is the check
}

constexpr XInputReport withByte(XInputReport in, std::size_t at, int value)
{
    in[at] = static_cast<std::uint8_t>(value);
    return in;
}

constexpr XInputReport withS16(XInputReport in, std::size_t at, int value)
{
    return withByte(withByte(in, at, value & 0xff), at + 1, (value >> 8) & 0xff);
}

constexpr int u16(const XboxReport &r, std::size_t at)
{
    return r[at] | (r[at + 1] << 8);
}

// Other messages are rejected.
static_assert(!raikiri::xinputToXbox(std::span{kIdleXInputReport}.first(kXInputReportSize - 1))); // too short
static_assert(!raikiri::xinputToXbox(withByte(kIdleXInputReport, 0, 0x01)));                      // LED status
static_assert(!raikiri::xinputToXbox(withByte(kIdleXInputReport, 1, 0x03)));                      // wrong length byte

// Idle.
constexpr XboxReport idle = translate(kIdleXInputReport);
static_assert(idle[0] == raikiri::kXboxReportID);
static_assert(u16(idle, 1) == 0x8000 && u16(idle, 5) == 0x8000); // X centred
static_assert(u16(idle, 3) == 0x7fff && u16(idle, 7) == 0x7fff); // Y centred, one step off
static_assert(u16(idle, 9) == 0 && u16(idle, 11) == 0);
static_assert(idle[13] == 0 && idle[14] == 0 && idle[15] == 0 && idle[16] == 0);

// Stick extremes: LX full left, LY full up, RX full right, RY full down.
constexpr XboxReport sticks =
    translate(withS16(withS16(withS16(withS16(kIdleXInputReport, 6, -32768), 8, 32767), 10, 32767), 12, -32768));
static_assert(u16(sticks, 1) == 0);      // left
static_assert(u16(sticks, 3) == 0);      // up
static_assert(u16(sticks, 5) == 0xffff); // right
static_assert(u16(sticks, 7) == 0xffff); // down

// Triggers.
constexpr XboxReport triggers = translate(withByte(withByte(kIdleXInputReport, 4, 255), 5, 128));
static_assert(u16(triggers, 9) == 1023);
static_assert(u16(triggers, 11) == 514);

constexpr bool triggerIsMonotonic()
{
    int last = -1;
    for (int v = 0; v <= 255; v++) {
        const int out = u16(translate(withByte(kIdleXInputReport, 4, v)), 9);
        if (out <= last || out > 1023) {
            return false;
        }
        last = out;
    }
    return true;
}
static_assert(triggerIsMonotonic());

// D-pad. XInput bits: 1 up, 2 down, 4 left, 8 right.
constexpr bool dpadGivesHat(int bits, std::uint8_t hat)
{
    const XboxReport out = translate(withByte(kIdleXInputReport, 2, bits));
    return out[13] == hat && out[14] == 0 && out[15] == 0; // the d-pad sets no button bit
}
static_assert(dpadGivesHat(0x0, 0));
static_assert(dpadGivesHat(0x1, 1)); // up
static_assert(dpadGivesHat(0x9, 2)); // up + right
static_assert(dpadGivesHat(0x8, 3)); // right
static_assert(dpadGivesHat(0xa, 4)); // down + right
static_assert(dpadGivesHat(0x2, 5)); // down
static_assert(dpadGivesHat(0x6, 6)); // down + left
static_assert(dpadGivesHat(0x4, 7)); // left
static_assert(dpadGivesHat(0x5, 8)); // up + left
static_assert(dpadGivesHat(0x3, 0)); // up + down cancel
static_assert(dpadGivesHat(0xc, 0)); // left + right cancel
static_assert(dpadGivesHat(0x7, 7)); // up + down + left -> left

// Buttons. `xinput` is a 16-bit mask (byte 2 low, byte 3 high); `byte` and `mask` are where the
// button lands in the Xbox report. Nothing else may be set.
constexpr bool buttonMapsTo(int xinput, std::size_t byte, int mask)
{
    const XboxReport out = translate(withByte(withByte(kIdleXInputReport, 2, xinput & 0xff), 3, xinput >> 8));
    return out[14] == (byte == 14 ? mask : 0) && out[15] == (byte == 15 ? mask : 0) && out[13] == 0;
}
static_assert(buttonMapsTo(0x1000, 14, 0x01)); // A
static_assert(buttonMapsTo(0x2000, 14, 0x02)); // B
static_assert(buttonMapsTo(0x4000, 14, 0x08)); // X
static_assert(buttonMapsTo(0x8000, 14, 0x10)); // Y
static_assert(buttonMapsTo(0x0100, 14, 0x40)); // LB
static_assert(buttonMapsTo(0x0200, 14, 0x80)); // RB
static_assert(buttonMapsTo(0x0020, 15, 0x04)); // Back
static_assert(buttonMapsTo(0x0010, 15, 0x08)); // Start
static_assert(buttonMapsTo(0x0400, 15, 0x10)); // Guide
static_assert(buttonMapsTo(0x0040, 15, 0x20)); // left stick click
static_assert(buttonMapsTo(0x0080, 15, 0x40)); // right stick click

// Everything at once.
constexpr XboxReport all = translate(withByte(withByte(kIdleXInputReport, 2, 0xf0), 3, 0xf7));
static_assert(all[14] == 0xdb && all[15] == 0x7c);

// Rumble. `report` is the Xbox report after its ID: motors, left trigger, right trigger, left,
// right, time, pause, repeats. Checks the two XInput motor bytes and the time to run.
constexpr bool rumbleGives(std::array<std::uint8_t, 8> report, std::uint8_t left, std::uint8_t right,
                           unsigned durationMs)
{
    std::array<std::uint8_t, raikiri::kXboxRumbleSize> in{raikiri::kXboxRumbleID};
    for (std::size_t i = 0; i < report.size(); i++) {
        in[i + 1] = report[i];
    }
    const auto out = raikiri::xboxRumbleToXInput(in);
    return out && out->command[0] == 0x00 && out->command[1] == 0x08 && out->command[2] == 0 &&
           out->command[3] == left && out->command[4] == right && out->command[5] == 0 && out->command[6] == 0 &&
           out->command[7] == 0 && out->durationMs == durationMs;
}
static_assert(rumbleGives({0x0f, 0, 0, 100, 100, 50, 0, 0}, 255, 255, 500)); // both at full for half a second
static_assert(rumbleGives({0x0f, 0, 0, 50, 20, 255, 0, 0}, 127, 51, 2550));  // strength is scaled
static_assert(rumbleGives({0x0f, 0, 0, 200, 0, 10, 0, 0}, 255, 0, 100));     // over 100 is clamped
static_assert(rumbleGives({0x02, 0, 0, 100, 100, 10, 0, 0}, 255, 0, 100));   // only the left motor is on
static_assert(rumbleGives({0x01, 0, 0, 100, 100, 10, 0, 0}, 0, 255, 100));   // only the right motor is on
static_assert(rumbleGives({0x0c, 100, 100, 100, 100, 10, 0, 0}, 0, 0, 0));   // trigger motors are dropped
static_assert(rumbleGives({0x0f, 0, 0, 0, 0, 255, 0, 0}, 0, 0, 0));          // zero strength is off
static_assert(rumbleGives({0x0f, 0, 0, 100, 100, 0, 0, 0}, 0, 0, 0));        // zero time is off
static_assert(rumbleGives({0x0f, 0, 0, 100, 100, 10, 5, 2}, 255, 255, 400)); // three runs and two pauses

// Other reports are rejected.
static_assert(!raikiri::xboxRumbleToXInput(std::array<std::uint8_t, 8>{raikiri::kXboxRumbleID})); // too short
static_assert(!raikiri::xboxRumbleToXInput(std::array<std::uint8_t, 9>{0x01}));                   // another report ID

} // namespace

int main()
{
    std::puts("ok");
}
