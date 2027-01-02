#import <Foundation/Foundation.h>

// Camera, photo, clipboard, and image-file OCR commands:
//   scan camera [SECONDS]   opens live camera OCR scanner in RemoteCompanion (60 s default, 180 max)
//   scan photo [SECONDS]    opens Photos picker + interactive OCR in RemoteCompanion (60 s default, 180 max)
//   scan clipboard          headlessly reads text from the image currently on the clipboard
//   scan file <PATH>        headlessly reads text from an image file on disk
NSString *RCScanCommand(NSString *cmd);
