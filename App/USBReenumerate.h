// Also the app's Swift bridging header (SWIFT_OBJC_BRIDGING_HEADER in project.yml).

#ifndef USBReenumerate_h
#define USBReenumerate_h

// Asks macOS to re-enumerate every connected USB device with these IDs, the same as unplugging
// it and plugging it back in. Returns how many devices were re-enumerated, or -1 if one was
// found but could not be.
int raikiri_usb_reenumerate(int vendorID, int productID);

#endif /* USBReenumerate_h */
