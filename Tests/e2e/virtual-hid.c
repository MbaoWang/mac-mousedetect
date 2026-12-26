// 建立一個虛擬 HID 指標裝置，直到行程被結束為止。只給 CI 使用。
// 用法：virtual-hid <名稱> <transport> <vendorID> <productID>
#include <CoreFoundation/CoreFoundation.h>
#include <IOKit/IOKitLib.h>
#include <stdio.h>
#include <stdlib.h>
#include <unistd.h>

typedef struct __IOHIDUserDevice *IOHIDUserDeviceRef;
extern IOHIDUserDeviceRef IOHIDUserDeviceCreateWithProperties(CFAllocatorRef, CFDictionaryRef, IOOptionBits);

static const UInt8 mouse_descriptor[] = {
    0x05, 0x01, 0x09, 0x02, 0xA1, 0x01, 0x09, 0x01, 0xA1, 0x00,             // Mouse / Pointer
    0x05, 0x09, 0x19, 0x01, 0x29, 0x03, 0x15, 0x00, 0x25, 0x01,             // 3 個按鍵
    0x95, 0x03, 0x75, 0x01, 0x81, 0x02, 0x95, 0x01, 0x75, 0x05, 0x81, 0x03,
    0x05, 0x01, 0x09, 0x30, 0x09, 0x31, 0x15, 0x81, 0x25, 0x7F,             // X / Y
    0x75, 0x08, 0x95, 0x02, 0x81, 0x06, 0xC0, 0xC0,
};

static void set_string(CFMutableDictionaryRef d, CFStringRef key, const char *value) {
    CFStringRef s = CFStringCreateWithCString(NULL, value, kCFStringEncodingUTF8);
    CFDictionarySetValue(d, key, s);
    CFRelease(s);
}

static void set_int(CFMutableDictionaryRef d, CFStringRef key, const char *value) {
    int v = (int)strtol(value, NULL, 0);
    CFNumberRef n = CFNumberCreate(NULL, kCFNumberIntType, &v);
    CFDictionarySetValue(d, key, n);
    CFRelease(n);
}

int main(int argc, char **argv) {
    if (argc != 5) return 64;
    CFMutableDictionaryRef p = CFDictionaryCreateMutable(
        NULL, 0, &kCFTypeDictionaryKeyCallBacks, &kCFTypeDictionaryValueCallBacks);
    CFDataRef descriptor = CFDataCreate(NULL, mouse_descriptor, sizeof(mouse_descriptor));
    CFDictionarySetValue(p, CFSTR("ReportDescriptor"), descriptor);
    set_string(p, CFSTR("Product"), argv[1]);
    set_string(p, CFSTR("Transport"), argv[2]);
    set_int(p, CFSTR("VendorID"), argv[3]);
    set_int(p, CFSTR("ProductID"), argv[4]);

    IOHIDUserDeviceRef device = IOHIDUserDeviceCreateWithProperties(NULL, p, 0);
    if (!device) {
        fprintf(stderr, "無法建立虛擬 HID 裝置\n");
        return 1;
    }
    printf("ready\n");
    fflush(stdout);
    CFRunLoopRunInMode(kCFRunLoopDefaultMode, 1e10, false);
    pause();
    return 0;
}
