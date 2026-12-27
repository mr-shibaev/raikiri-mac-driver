// In C, not Swift: the IOKit USB plug-in interface is a table of C function pointers reached
// through UUID macros that Swift does not import.

#include "USBReenumerate.h"

#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOCFPlugIn.h>
#include <IOKit/IOKitLib.h>
#include <IOKit/usb/IOUSBLib.h>

int raikiri_usb_reenumerate(int vendorID, int productID)
{
    io_iterator_t iterator;
    if (IOServiceGetMatchingServices(kIOMainPortDefault, IOServiceMatching(kIOUSBDeviceClassName), &iterator) !=
        KERN_SUCCESS) {
        return 0;
    }
    int count = 0;
    for (io_service_t service; (service = IOIteratorNext(iterator)); IOObjectRelease(service)) {
        IOCFPlugInInterface **plugin = NULL;
        SInt32 score;
        if (IOCreatePlugInInterfaceForService(service, kIOUSBDeviceUserClientTypeID, kIOCFPlugInInterfaceID, &plugin,
                                              &score) != KERN_SUCCESS ||
            plugin == NULL) {
            continue;
        }
        IOUSBDeviceInterface187 **device = NULL;
        (*plugin)->QueryInterface(plugin, CFUUIDGetUUIDBytes(kIOUSBDeviceInterfaceID187), (LPVOID *)&device);
        (*plugin)->Release(plugin);
        if (device == NULL) {
            continue;
        }
        UInt16 vendor = 0;
        UInt16 product = 0;
        (*device)->GetDeviceVendor(device, &vendor);
        (*device)->GetDeviceProduct(device, &product);
        if (vendor == vendorID && product == productID) {
            IOReturn result = (*device)->USBDeviceOpen(device);
            if (result == kIOReturnSuccess) {
                result = (*device)->USBDeviceReEnumerate(device, 0);
                (*device)->USBDeviceClose(device);
            }
            if (result != kIOReturnSuccess) {
                count = -1;
            } else if (count >= 0) {
                count++;
            }
        }
        (*device)->Release(device);
    }
    IOObjectRelease(iterator);
    return count;
}
