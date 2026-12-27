#include <algorithm>
#include <array>
#include <new>
#include <optional>
#include <span>

#include <DriverKit/IOBufferMemoryDescriptor.h>
#include <DriverKit/IOLib.h>
#include <DriverKit/OSCollections.h>
#include <DriverKit/OSSharedPtr.h>
#include <HIDDriverKit/HIDDriverKit.h>
#include <USBDriverKit/USBDriverKit.h>
#include <os/log.h>

#include "RaikiriGamepad.h"
#include "RaikiriReport.h"

#define LOG(fmt, ...) os_log(OS_LOG_DEFAULT, "Raikiri: " fmt, ##__VA_ARGS__)

namespace {

// Interrupt endpoints of the XInput interface, the same on the dongle and on the cable.
constexpr uint8_t kInEndpoint = 0x81;
constexpr uint8_t kOutEndpoint = 0x02;
constexpr uint32_t kInBufferSize = 64; // the endpoint's wMaxPacketSize

// ponytail: failed reads are retried at once, with no delay, and reading stops for good after
// this many failures in a row; writes (rumble) stop the same way. Enough for a one-off error; if
// a real device shows errors that last longer, retry from a timer instead. Unplugging,
// controller power-off and Mac sleep do not get here: macOS removes the device and starts the
// driver afresh.
constexpr uint32_t kMaxFailures = 5;

// The motors run this much longer than a rumble report asks for. GameController asks for 100 ms
// and repeats the report every 100 ms; without the margin the motors would be switched off for
// a moment just before each repeat.
constexpr uint32_t kRumbleMarginMs = 50;

// The first few output reports after Start are logged byte by byte, to see what apps send.
constexpr uint32_t kLoggedOutputReports = 5;

// HID report descriptor, laid out as RaikiriReport.h describes: input report ID 1 (16 bytes) and
// rumble output report ID 3 (8 bytes).
// clang-format off
constexpr auto kReportDescriptor = std::to_array<uint8_t>({
    0x05, 0x01,                   // Usage Page (Generic Desktop)
    0x09, 0x05,                   // Usage (Game Pad)
    0xa1, 0x01,                   // Collection (Application)
    0x85, 0x01,                   //   Report ID (1)

    0x09, 0x01,                   //   Usage (Pointer): left stick
    0xa1, 0x00,                   //   Collection (Physical)
    0x09, 0x30,                   //     Usage (X)
    0x09, 0x31,                   //     Usage (Y)
    0x15, 0x00,                   //     Logical Minimum (0)
    0x27, 0xff, 0xff, 0x00, 0x00, //     Logical Maximum (65535)
    0x75, 0x10,                   //     Report Size (16)
    0x95, 0x02,                   //     Report Count (2)
    0x81, 0x02,                   //     Input (Data, Variable, Absolute)
    0xc0,                         //   End Collection

    0x09, 0x01,                   //   Usage (Pointer): right stick
    0xa1, 0x00,                   //   Collection (Physical)
    0x09, 0x32,                   //     Usage (Z)
    0x09, 0x35,                   //     Usage (Rz)
    0x15, 0x00,                   //     Logical Minimum (0)
    0x27, 0xff, 0xff, 0x00, 0x00, //     Logical Maximum (65535)
    0x75, 0x10,                   //     Report Size (16)
    0x95, 0x02,                   //     Report Count (2)
    0x81, 0x02,                   //     Input (Data, Variable, Absolute)
    0xc0,                         //   End Collection

    0x05, 0x02,                   //   Usage Page (Simulation Controls)
    0x09, 0xc5,                   //   Usage (Brake): left trigger
    0x15, 0x00,                   //   Logical Minimum (0)
    0x26, 0xff, 0x03,             //   Logical Maximum (1023)
    0x75, 0x0a,                   //   Report Size (10)
    0x95, 0x01,                   //   Report Count (1)
    0x81, 0x02,                   //   Input (Data, Variable, Absolute)
    0x75, 0x06,                   //   Report Size (6)
    0x81, 0x03,                   //   Input (Constant): padding
    0x09, 0xc4,                   //   Usage (Accelerator): right trigger
    0x75, 0x0a,                   //   Report Size (10)
    0x81, 0x02,                   //   Input (Data, Variable, Absolute)
    0x75, 0x06,                   //   Report Size (6)
    0x81, 0x03,                   //   Input (Constant): padding

    0x05, 0x01,                   //   Usage Page (Generic Desktop)
    0x09, 0x39,                   //   Usage (Hat Switch): d-pad
    0x15, 0x01,                   //   Logical Minimum (1)
    0x25, 0x08,                   //   Logical Maximum (8)
    0x35, 0x00,                   //   Physical Minimum (0)
    0x46, 0x3b, 0x01,             //   Physical Maximum (315)
    0x66, 0x14, 0x00,             //   Unit (Degrees)
    0x75, 0x04,                   //   Report Size (4)
    0x95, 0x01,                   //   Report Count (1)
    0x81, 0x42,                   //   Input (Data, Variable, Absolute, Null State)
    0x35, 0x00,                   //   Physical Minimum (0)
    0x45, 0x00,                   //   Physical Maximum (0)
    0x65, 0x00,                   //   Unit (None)
    0x81, 0x03,                   //   Input (Constant): padding

    0x05, 0x09,                   //   Usage Page (Button)
    0x19, 0x01,                   //   Usage Minimum (1)
    0x29, 0x0f,                   //   Usage Maximum (15)
    0x15, 0x00,                   //   Logical Minimum (0)
    0x25, 0x01,                   //   Logical Maximum (1)
    0x75, 0x01,                   //   Report Size (1)
    0x95, 0x0f,                   //   Report Count (15)
    0x81, 0x02,                   //   Input (Data, Variable, Absolute)
    0x95, 0x01,                   //   Report Count (1)
    0x81, 0x03,                   //   Input (Constant): padding

    0x05, 0x0c,                   //   Usage Page (Consumer)
    0x0a, 0xb2, 0x00,             //   Usage (Record): Share button
    0x95, 0x01,                   //   Report Count (1)
    0x81, 0x02,                   //   Input (Data, Variable, Absolute)
    0x75, 0x07,                   //   Report Size (7)
    0x81, 0x03,                   //   Input (Constant): padding

    0x05, 0x0f,                   //   Usage Page (Physical Interface Device)
    0x09, 0x21,                   //   Usage (Set Effect Report): rumble
    0x85, 0x03,                   //   Report ID (3)
    0xa1, 0x02,                   //   Collection (Logical)
    0x09, 0x97,                   //     Usage (DC Enable Actuators): one bit per motor
    0x15, 0x00,                   //     Logical Minimum (0)
    0x25, 0x0f,                   //     Logical Maximum (15)
    0x75, 0x04,                   //     Report Size (4)
    0x95, 0x01,                   //     Report Count (1)
    0x91, 0x02,                   //     Output (Data, Variable, Absolute)
    0x91, 0x03,                   //     Output (Constant): padding
    0x09, 0x70,                   //     Usage (Magnitude): left trigger, right trigger, left, right
    0x25, 0x64,                   //     Logical Maximum (100)
    0x75, 0x08,                   //     Report Size (8)
    0x95, 0x04,                   //     Report Count (4)
    0x91, 0x02,                   //     Output (Data, Variable, Absolute)
    0x09, 0x50,                   //     Usage (Duration)
    0x66, 0x01, 0x10,             //     Unit (Seconds)
    0x55, 0x0e,                   //     Unit Exponent (-2)
    0x26, 0xff, 0x00,             //     Logical Maximum (255)
    0x95, 0x01,                   //     Report Count (1)
    0x91, 0x02,                   //     Output (Data, Variable, Absolute)
    0x09, 0xa7,                   //     Usage (Start Delay)
    0x91, 0x02,                   //     Output (Data, Variable, Absolute)
    0x65, 0x00,                   //     Unit (None)
    0x55, 0x00,                   //     Unit Exponent (0)
    0x09, 0x7c,                   //     Usage (Loop Count)
    0x91, 0x02,                   //     Output (Data, Variable, Absolute)
    0xc0,                         //   End Collection
    0xc0,                         // End Collection
});
// clang-format on

} // namespace

// Created with new and destroyed with delete, so the smart pointers release what they hold.
struct RaikiriGamepad_IVars {
    OSSharedPtr<IOUSBHostInterface> interface;
    OSSharedPtr<IOUSBHostPipe> inPipe;
    OSSharedPtr<IOBufferMemoryDescriptor> inBuffer; // raw XInput report from the controller
    OSSharedPtr<IOBufferMemoryDescriptor> report;   // translated report handed to the HID stack
    OSSharedPtr<OSAction> readAction;
    bool stopping = false;     // Stop has begun: a failed read is our own abort, not an error
    uint32_t readFailures = 0; // failed reads in a row

    // Rumble. Without an out pipe (outPipe is null) rumble reports are accepted and dropped.
    OSSharedPtr<IOUSBHostPipe> outPipe;
    OSSharedPtr<IOBufferMemoryDescriptor> outBuffer; // XInput rumble command on its way
    OSSharedPtr<OSAction> writeAction;
    OSSharedPtr<IOTimerDispatchSource> rumbleTimer; // switches the motors off when their time is up
    OSSharedPtr<OSAction> rumbleTimerAction;
    bool writing = false;                               // outBuffer is in use by a write
    std::optional<raikiri::XInputRumble> pendingRumble; // the command to send after that write
    uint32_t writeFailures = 0;                         // failed writes in a row
    uint32_t outputReports = 0;                         // output reports received, for logging
};

bool RaikiriGamepad::init()
{
    if (!super::init()) {
        return false;
    }
    ivars = new (std::nothrow) RaikiriGamepad_IVars;
    return ivars != nullptr;
}

void RaikiriGamepad::free()
{
    delete ivars;
    ivars = nullptr;
    super::free();
}

// Called by IOUserHIDDevice::Start before it asks for the device description.
bool RaikiriGamepad::handleStart(IOService *provider)
{
    if (!super::handleStart(provider)) {
        return false;
    }

    ivars->interface.reset(OSDynamicCast(IOUSBHostInterface, provider), OSRetain);
    if (!ivars->interface) {
        LOG("provider is not an IOUSBHostInterface");
        return false;
    }
    if (const auto ret = ivars->interface->Open(this, 0, nullptr); ret != kIOReturnSuccess) {
        LOG("interface Open failed 0x%x", ret);
        return false;
    }
    if (const auto ret = ivars->interface->CopyPipe(kInEndpoint, ivars->inPipe.attach()); ret != kIOReturnSuccess) {
        LOG("CopyPipe(0x%02x) failed 0x%x", kInEndpoint, ret);
        return false;
    }
    if (const auto ret =
            ivars->interface->CreateIOBuffer(kIOMemoryDirectionIn, kInBufferSize, ivars->inBuffer.attach());
        ret != kIOReturnSuccess) {
        LOG("CreateIOBuffer failed 0x%x", ret);
        return false;
    }
    if (const auto ret = IOBufferMemoryDescriptor::Create(kIOMemoryDirectionInOut, raikiri::kXboxReportSize, 0,
                                                          ivars->report.attach());
        ret != kIOReturnSuccess) {
        LOG("report buffer Create failed 0x%x", ret);
        return false;
    }
    ivars->report->SetLength(raikiri::kXboxReportSize);
    if (const auto ret = CreateActionReadComplete(0, ivars->readAction.attach()); ret != kIOReturnSuccess) {
        LOG("CreateActionReadComplete failed 0x%x", ret);
        return false;
    }
    return true;
}

OSDictionary *RaikiriGamepad::newDeviceDescription()
{
    auto *description = OSDictionary::withCapacity(8);
    if (description == nullptr) {
        return nullptr;
    }
    // The identity of an Xbox Wireless Controller (Series X|S) on Bluetooth LE. GameController
    // only accepts a third-party driver's device under one of a few identities; this is one.
    // The IDs, version and transport must be Microsoft's. The names need not be, so they say
    // what the device really is: they come from the device's entry in Info.plist, which macOS
    // copies into this service's properties.
    OSDictionarySetUInt64Value(description, kIOHIDVendorIDKey, 0x045e);
    OSDictionarySetUInt64Value(description, kIOHIDProductIDKey, 0x0b13);
    OSDictionarySetUInt64Value(description, kIOHIDVersionNumberKey, 0x0517);
    OSDictionarySetStringValue(description, kIOHIDTransportKey, "BluetoothLowEnergy");
    OSSharedPtr<OSDictionary> own;
    if (CopyProperties(own.attach()) != kIOReturnSuccess || !own) {
        LOG("CopyProperties failed, the device has no name");
        return description;
    }
    for (const char *key : {kIOHIDManufacturerKey, kIOHIDProductKey}) {
        if (const auto *name = OSDynamicCast(OSString, own->getObject(key)); name != nullptr) {
            description->setObject(key, name);
        } else {
            LOG("Info.plist entry has no %{public}s", key);
        }
    }
    return description;
}

OSData *RaikiriGamepad::newReportDescriptor()
{
    return OSData::withBytes(kReportDescriptor.data(), kReportDescriptor.size());
}

kern_return_t IMPL(RaikiriGamepad, Start)
{
    if (const auto ret = Start(provider, SUPERDISPATCH); ret != kIOReturnSuccess) {
        LOG("super Start failed 0x%x", ret);
        // Nobody stops a service whose start failed, and this driver's process lives until its
        // service has stopped: left alone it stays forever and blocks the next driver update.
        // It happens when the controller vanishes mid-start, as it does for a moment when a
        // charging cable is plugged in while it works over the receiver.
        Stop(provider, SUPERDISPATCH);
        return ret;
    }

    // Rumble is optional: if any part of it cannot be set up, the gamepad works without it.
    // The out buffer is InOut, not Out: an Out buffer is read-only for the driver itself, and
    // filling it crashes.
    OSSharedPtr<IODispatchQueue> queue;
    if (ivars->interface->CopyPipe(kOutEndpoint, ivars->outPipe.attach()) != kIOReturnSuccess ||
        ivars->interface->CreateIOBuffer(kIOMemoryDirectionInOut, raikiri::kXInputRumbleOff.size(),
                                         ivars->outBuffer.attach()) != kIOReturnSuccess ||
        CreateActionWriteComplete(0, ivars->writeAction.attach()) != kIOReturnSuccess ||
        CopyDispatchQueue(kIOServiceDefaultQueueName, queue.attach()) != kIOReturnSuccess ||
        IOTimerDispatchSource::Create(queue.get(), ivars->rumbleTimer.attach()) != kIOReturnSuccess ||
        CreateActionRumbleTimeout(0, ivars->rumbleTimerAction.attach()) != kIOReturnSuccess ||
        ivars->rumbleTimer->SetHandler(ivars->rumbleTimerAction.get()) != kIOReturnSuccess) {
        LOG("rumble setup failed, working without rumble");
        ivars->outPipe.reset();
    }

    if (const auto ret = ivars->inPipe->AsyncIO(ivars->inBuffer.get(), kInBufferSize, ivars->readAction.get(), 0);
        ret != kIOReturnSuccess) {
        LOG("first AsyncIO failed 0x%x", ret);
        Stop(provider, SUPERDISPATCH); // as above
        return ret;
    }
    LOG("Start: reading endpoint 0x%02x", kInEndpoint);
    return RegisterService();
}

void RaikiriGamepad::publish(const uint8_t *xinput, uint32_t length, uint64_t timestamp)
{
    const auto report = raikiri::xinputToXbox(std::span{xinput, length});
    IOAddressSegment out{};
    if (!report || !ivars->report || ivars->report->GetAddressRange(&out) != kIOReturnSuccess) {
        return;
    }
    std::ranges::copy(*report, reinterpret_cast<uint8_t *>(out.address));
    handleReport(timestamp, ivars->report.get(), raikiri::kXboxReportSize, kIOHIDReportTypeInput, 0);
}

void RaikiriGamepad::releaseAll()
{
    publish(raikiri::kIdleXInputReport.data(), raikiri::kIdleXInputReport.size(), mach_absolute_time());
}

kern_return_t RaikiriGamepad::setReport(IOMemoryDescriptor *report, IOHIDReportType reportType, IOOptionBits options,
                                        uint32_t completionTimeout, OSAction *action)
{
    (void)options; // the report ID is also the report's first byte
    (void)completionTimeout;
    OSSharedPtr<IOMemoryMap> map;
    if (reportType != kIOHIDReportTypeOutput || report == nullptr || ivars->stopping) {
        return kIOReturnUnsupported;
    }
    if (const auto ret = report->CreateMapping(kIOMemoryMapReadOnly, 0, 0, 0, 0, map.attach());
        ret != kIOReturnSuccess) {
        return ret;
    }
    const std::span bytes{reinterpret_cast<const uint8_t *>(map->GetAddress()), map->GetLength()};
    const auto rumble = raikiri::xboxRumbleToXInput(bytes);

    if (ivars->outputReports < kLoggedOutputReports) {
        ivars->outputReports++;
        std::array<uint8_t, raikiri::kXboxRumbleSize> head{};
        std::ranges::copy(bytes.first(std::min(bytes.size(), head.size())), head.begin());
        LOG("output report, %zu bytes, %{public}s: %02x %02x %02x %02x %02x %02x %02x %02x %02x", bytes.size(),
            rumble ? "rumble" : "ignored", head[0], head[1], head[2], head[3], head[4], head[5], head[6], head[7],
            head[8]);
    }
    if (!rumble) {
        return kIOReturnUnsupported;
    }

    sendRumble(rumble->command.data());
    // XInput motors run until told to stop; the report says for how long, so a timer stops them.
    // Without it an app that quits in the middle of a rumble would leave them running.
    if (rumble->durationMs != 0 && ivars->outPipe) {
        mach_timebase_info_data_t timebase{};
        mach_timebase_info(&timebase);
        const uint64_t ticks = (rumble->durationMs + kRumbleMarginMs) * 1'000'000ULL * timebase.denom / timebase.numer;
        ivars->rumbleTimer->WakeAtTime(kIOTimerClockMachAbsoluteTime, mach_absolute_time() + ticks, 0);
    }
    CompleteReport(action, kIOReturnSuccess, static_cast<uint32_t>(bytes.size()));
    return kIOReturnSuccess;
}

void RaikiriGamepad::sendRumble(const uint8_t *command)
{
    raikiri::XInputRumble next{};
    std::ranges::copy_n(command, next.size(), next.begin());
    if (!ivars->outPipe || ivars->stopping || ivars->writeFailures >= kMaxFailures) {
        return;
    }
    if (ivars->writing) {
        ivars->pendingRumble = next;
        return;
    }
    IOAddressSegment out{};
    if (ivars->outBuffer->GetAddressRange(&out) != kIOReturnSuccess) {
        return;
    }
    std::ranges::copy(next, reinterpret_cast<uint8_t *>(out.address));
    if (const auto ret = ivars->outPipe->AsyncIO(ivars->outBuffer.get(), next.size(), ivars->writeAction.get(), 0);
        ret != kIOReturnSuccess) {
        LOG("rumble AsyncIO failed 0x%x", ret);
        return;
    }
    ivars->writing = true;
}

void IMPL(RaikiriGamepad, WriteComplete)
{
    (void)action; // named by the IMPL macro, not needed here
    (void)actualByteCount;
    (void)completionTimestamp;
    ivars->writing = false;
    if (ivars->stopping) {
        return;
    }
    if (status != kIOReturnSuccess) {
        ivars->writeFailures++;
        LOG("rumble write failed 0x%x, %u in a row", status, ivars->writeFailures);
        if (ivars->writeFailures >= kMaxFailures) {
            LOG("rumble stopped");
        }
    } else {
        ivars->writeFailures = 0;
    }
    if (const auto next = ivars->pendingRumble) {
        ivars->pendingRumble.reset();
        sendRumble(next->data());
    }
}

void IMPL(RaikiriGamepad, RumbleTimeout)
{
    (void)action; // named by the IMPL macro, not needed here
    (void)time;
    sendRumble(raikiri::kXInputRumbleOff.data());
}

// ponytail: Stop does not switch the motors off. If the driver is removed in the middle of a
// rumble, they run until the controller is switched off or reconnected; send the off command
// here, and wait for it, if that turns out to happen.
kern_return_t IMPL(RaikiriGamepad, Stop)
{
    LOG("Stop");
    ivars->stopping = true;
    releaseAll();
    if (ivars->rumbleTimer) {
        ivars->rumbleTimer->Cancel(^{
        });
    }
    if (ivars->outPipe) {
        ivars->outPipe->Abort(kIOUSBAbortSynchronous, kIOReturnAborted, this);
    }
    if (ivars->inPipe) {
        ivars->inPipe->Abort(kIOUSBAbortSynchronous, kIOReturnAborted, this);
    }
    if (ivars->interface) {
        ivars->interface->Close(this, 0);
    }
    return Stop(provider, SUPERDISPATCH);
}

void IMPL(RaikiriGamepad, ReadComplete)
{
    (void)action; // named by the IMPL macro, not needed here
    if (ivars->stopping) {
        return;
    }
    if (status != kIOReturnSuccess) {
        // The device is gone (Stop follows) or the transfer failed. Whatever was held is
        // released: no report will come to release it.
        ivars->readFailures++;
        LOG("read failed 0x%x, %u in a row", status, ivars->readFailures);
        releaseAll();
        if (ivars->readFailures >= kMaxFailures) {
            LOG("reading stopped");
            return;
        }
    } else {
        ivars->readFailures = 0;
        if (IOAddressSegment in{}; ivars->inBuffer->GetAddressRange(&in) == kIOReturnSuccess) {
            publish(reinterpret_cast<const uint8_t *>(in.address), actualByteCount, completionTimestamp);
        }
    }

    if (const auto ret = ivars->inPipe->AsyncIO(ivars->inBuffer.get(), kInBufferSize, ivars->readAction.get(), 0);
        ret != kIOReturnSuccess) {
        LOG("AsyncIO failed 0x%x, reading stopped", ret);
    }
}
