#import <UIKit/UIKit.h>
#import "RCAppDelegate.h"
#import "RCDocumentsPaths.h"

int main(int argc, char *argv[]) {
    @try {
        @autoreleasepool {
            return UIApplicationMain(argc, argv, nil, NSStringFromClass([RCAppDelegate class]));
        }
    } @catch (NSException *exception) {
        NSString *logPath = RCDocsWritePath(@"rclog.txt");
        NSFileHandle *fh__ = [NSFileHandle fileHandleForWritingAtPath:logPath];
        if (!fh__) {
            [@"" writeToFile:logPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
            fh__ = [NSFileHandle fileHandleForWritingAtPath:logPath];
        }
        [fh__ seekToEndOfFile];
        NSString *line__ = [NSString stringWithFormat:@"MAIN CRASH: %@ - %@\n%@\n", exception.name, exception.reason, exception.callStackSymbols];
        [fh__ writeData:[line__ dataUsingEncoding:NSUTF8StringEncoding]];
        [fh__ closeFile];
        @throw;
    }
}
