#import "RCScanOCR.h"
#import <Vision/Vision.h>
#import <os/lock.h>
#import <sys/stat.h>
#import "../Tweak/RCSpawn.h"

@implementation RCScanTextLine
@end

static NSString *const kRCScanOCRErrorDomain = @"com.saihgupr.remotecompanion.scan-ocr";
static os_unfair_lock g_liveBusyLock = OS_UNFAIR_LOCK_INIT;
static BOOL g_liveBusy = NO;
static int g_ocrStrategy = 0; // 0: in-process accurate, 1: rc-ocr accurate, 2: in-process fast

@implementation RCScanOCR

+ (dispatch_queue_t)ocrQueue {
    static dispatch_queue_t queue;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        queue = dispatch_queue_create("com.saihgupr.remotecompanion.scan-ocr", DISPATCH_QUEUE_SERIAL);
    });
    return queue;
}

+ (CGImagePropertyOrientation)cgOrientationFromImageOrientation:(UIImageOrientation)orientation {
    switch (orientation) {
        case UIImageOrientationUp: return kCGImagePropertyOrientationUp;
        case UIImageOrientationDown: return kCGImagePropertyOrientationDown;
        case UIImageOrientationLeft: return kCGImagePropertyOrientationLeft;
        case UIImageOrientationRight: return kCGImagePropertyOrientationRight;
        case UIImageOrientationUpMirrored: return kCGImagePropertyOrientationUpMirrored;
        case UIImageOrientationDownMirrored: return kCGImagePropertyOrientationDownMirrored;
        case UIImageOrientationLeftMirrored: return kCGImagePropertyOrientationLeftMirrored;
        case UIImageOrientationRightMirrored: return kCGImagePropertyOrientationRightMirrored;
    }
    return kCGImagePropertyOrientationUp;
}

+ (UIImage *)normalizedImage:(UIImage *)image maxDimension:(CGFloat)maxDim {
    if (!image || image.size.width <= 0 || image.size.height <= 0) return nil;
    // Pixel dimensions in the upright orientation.
    CGSize target = CGSizeMake(image.size.width * image.scale, image.size.height * image.scale);
    if (target.width <= 0 || target.height <= 0) target = image.size;
    if (maxDim > 0 && (target.width > maxDim || target.height > maxDim)) {
        CGFloat factor = maxDim / MAX(target.width, target.height);
        target.width = floor(target.width * factor + 0.5);
        target.height = floor(target.height * factor + 0.5);
    }
    // Keep even width for Vision pixel buffers.
    NSInteger w = MAX(2, ((NSInteger)target.width) & ~1L);
    NSInteger h = MAX(2, (NSInteger)target.height);
    if (image.imageOrientation == UIImageOrientationUp &&
        image.CGImage &&
        (NSInteger)CGImageGetWidth(image.CGImage) == w &&
        (NSInteger)CGImageGetHeight(image.CGImage) == h) {
        return image;
    }
    UIGraphicsImageRendererFormat *fmt = [UIGraphicsImageRendererFormat defaultFormat];
    fmt.scale = 1.0;
    fmt.opaque = YES;
    UIGraphicsImageRenderer *renderer = [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(w, h) format:fmt];
    return [renderer imageWithActions:^(__unused UIGraphicsImageRendererContext *ctx) {
        [image drawInRect:CGRectMake(0, 0, w, h)];
    }];
}

+ (VNRecognizeTextRequest *)requestWithAccurate:(BOOL)accurate languageCorrection:(BOOL)correct {
    VNRecognizeTextRequest *req = [[VNRecognizeTextRequest alloc] init];
    req.recognitionLevel = accurate ? VNRequestTextRecognitionLevelAccurate : VNRequestTextRecognitionLevelFast;
    req.usesLanguageCorrection = correct;
    if (correct) {
        if (@available(iOS 16.0, *)) {
            req.revision = VNRecognizeTextRequestRevision3;
            if ([req respondsToSelector:@selector(setAutomaticallyDetectsLanguage:)]) {
                req.automaticallyDetectsLanguage = YES;
            }
        }
    }
    return req;
}

+ (NSArray<RCScanTextLine *> *)linesFromRequest:(VNRecognizeTextRequest *)req {
    NSMutableArray<RCScanTextLine *> *items = [NSMutableArray array];
    for (VNRecognizedTextObservation *obs in req.results) {
        VNRecognizedText *best = [obs topCandidates:1].firstObject;
        if (!best) continue;
        NSString *text = [best.string stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!text.length) continue;
        CGRect b = obs.boundingBox; // normalized bottom-left
        RCScanTextLine *line = [RCScanTextLine new];
        line.text = text;
        line.confidence = best.confidence;
        line.normalizedRect = CGRectMake(b.origin.x, 1.0 - b.origin.y - b.size.height, b.size.width, b.size.height);
        [items addObject:line];
    }
    return items;
}

+ (NSArray<RCScanTextLine *> *)runHelperForImage:(UIImage *)image
                              languageCorrection:(BOOL)correct
                                           error:(NSError **)errorOut {
    NSString *tool = rc_tool_path(@"rc-ocr");
    if (!tool) {
        if (errorOut) {
            *errorOut = [NSError errorWithDomain:kRCScanOCRErrorDomain code:1
                                        userInfo:@{ NSLocalizedDescriptionKey: @"rc-ocr helper is not installed" }];
        }
        return nil;
    }
    NSData *jpeg = UIImageJPEGRepresentation(image, 0.92);
    if (!jpeg) {
        if (errorOut) {
            *errorOut = [NSError errorWithDomain:kRCScanOCRErrorDomain code:2
                                        userInfo:@{ NSLocalizedDescriptionKey: @"Could not encode image for OCR" }];
        }
        return nil;
    }
    NSString *tmpPath = [NSString stringWithFormat:@"/var/mobile/tmp/rc-scan-ocr-%d-%@.jpg",
                         getpid(), [NSUUID UUID].UUIDString];
    if (![jpeg writeToFile:tmpPath atomically:YES]) {
        if (errorOut) {
            *errorOut = [NSError errorWithDomain:kRCScanOCRErrorDomain code:3
                                        userInfo:@{ NSLocalizedDescriptionKey: @"Could not write temporary OCR image" }];
        }
        return nil;
    }
    chmod(tmpPath.fileSystemRepresentation, 0600);

    NSMutableArray<NSString *> *args = [NSMutableArray arrayWithObject:tmpPath];
    [args addObjectsFromArray:@[@"--orient", @"1"]];
    if (correct) [args addObject:@"--correct"];

    NSString *output = nil;
    int code = rc_run_tool(tool, args, 15.0, &output);
    [[NSFileManager defaultManager] removeItemAtPath:tmpPath error:nil];

    if (code != 0) {
        if (errorOut) {
            NSString *msg = output.length ? output : @"rc-ocr failed";
            *errorOut = [NSError errorWithDomain:kRCScanOCRErrorDomain code:code
                                        userInfo:@{ NSLocalizedDescriptionKey: msg }];
        }
        return nil;
    }

    double W = image.CGImage ? (double)CGImageGetWidth(image.CGImage) : image.size.width;
    double H = image.CGImage ? (double)CGImageGetHeight(image.CGImage) : image.size.height;
    if (W <= 0 || H <= 0) return @[];

    NSMutableArray<RCScanTextLine *> *items = [NSMutableArray array];
    for (NSString *row in [output componentsSeparatedByString:@"\n"]) {
        NSArray<NSString *> *fields = [row componentsSeparatedByString:@"\t"];
        if (fields.count < 6) continue;
        NSString *text = [[[fields subarrayWithRange:NSMakeRange(5, fields.count - 5)] componentsJoinedByString:@" "]
                          stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!text.length) continue;
        RCScanTextLine *line = [RCScanTextLine new];
        line.normalizedRect = CGRectMake([fields[0] doubleValue] / W,
                                         [fields[1] doubleValue] / H,
                                         [fields[2] doubleValue] / W,
                                         [fields[3] doubleValue] / H);
        line.confidence = [fields[4] floatValue];
        line.text = text;
        [items addObject:line];
    }
    return items;
}

+ (void)recognizeInImage:(UIImage *)image
                accurate:(BOOL)accurate
      languageCorrection:(BOOL)languageCorrection
              completion:(void (^)(NSArray<RCScanTextLine *> * _Nullable, NSError * _Nullable))completion {
    if (!image) {
        dispatch_async(dispatch_get_main_queue(), ^{
            NSError *err = [NSError errorWithDomain:kRCScanOCRErrorDomain code:4
                                           userInfo:@{ NSLocalizedDescriptionKey: @"No image to read" }];
            if (completion) completion(nil, err);
        });
        return;
    }

    dispatch_async([self ocrQueue], ^{
        @autoreleasepool {
            UIImage *prepared = [self normalizedImage:image maxDimension:2048.0];
            CGImageRef cgImg = prepared.CGImage;
            if (!prepared || !cgImg) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    NSError *err = [NSError errorWithDomain:kRCScanOCRErrorDomain code:5
                                                   userInfo:@{ NSLocalizedDescriptionKey: @"Invalid image data" }];
                    if (completion) completion(nil, err);
                });
                return;
            }

            NSArray<RCScanTextLine *> *lines = nil;
            NSError *finalError = nil;

            int strategy = accurate ? g_ocrStrategy : 2;
            if (accurate && strategy == 1) {
                NSError *helperErr = nil;
                lines = [self runHelperForImage:prepared languageCorrection:languageCorrection error:&helperErr];
                if (!lines) {
                    strategy = 2;
                    g_ocrStrategy = 2;
                }
            }

            if (!lines) {
                for (int quick = (strategy == 2) ? 1 : 0; quick <= 1; quick++) {
                    VNRecognizeTextRequest *req = [self requestWithAccurate:!quick languageCorrection:languageCorrection];
                    VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCGImage:cgImg
                                                                                        orientation:kCGImagePropertyOrientationUp
                                                                                            options:@{}];
                    NSError *err = nil;
                    [handler performRequests:@[req] error:&err];
                    if (!err) {
                        lines = [self linesFromRequest:req];
                        finalError = nil;
                        break;
                    }
                    finalError = err;
                    if (!quick) {
                        NSError *helperErr = nil;
                        NSArray<RCScanTextLine *> *helperLines = [self runHelperForImage:prepared
                                                                      languageCorrection:languageCorrection
                                                                                   error:&helperErr];
                        if (helperLines) {
                            g_ocrStrategy = 1;
                            lines = helperLines;
                            finalError = nil;
                            break;
                        }
                        g_ocrStrategy = 2;
                    }
                }
            }

            dispatch_async(dispatch_get_main_queue(), ^{
                if (completion) completion(lines, finalError);
            });
        }
    });
}

+ (BOOL)recognizeLivePixelBuffer:(CVPixelBufferRef)pixelBuffer
                     orientation:(CGImagePropertyOrientation)orientation
              languageCorrection:(BOOL)languageCorrection
                      completion:(void (^)(NSArray<RCScanTextLine *> * _Nullable))completion {
    if (!pixelBuffer) return NO;
    os_unfair_lock_lock(&g_liveBusyLock);
    if (g_liveBusy) {
        os_unfair_lock_unlock(&g_liveBusyLock);
        return NO;
    }
    g_liveBusy = YES;
    os_unfair_lock_unlock(&g_liveBusyLock);

    CVPixelBufferRetain(pixelBuffer);
    dispatch_async([self ocrQueue], ^{
        NSArray<RCScanTextLine *> *result = nil;
        @autoreleasepool {
            VNRecognizeTextRequest *req = [self requestWithAccurate:NO languageCorrection:languageCorrection];
            VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCVPixelBuffer:pixelBuffer
                                                                                      orientation:orientation
                                                                                          options:@{}];
            NSError *err = nil;
            [handler performRequests:@[req] error:&err];
            if (!err) {
                result = [self linesFromRequest:req];
            }
        }
        CVPixelBufferRelease(pixelBuffer);
        os_unfair_lock_lock(&g_liveBusyLock);
        g_liveBusy = NO;
        os_unfair_lock_unlock(&g_liveBusyLock);
        dispatch_async(dispatch_get_main_queue(), ^{
            if (completion) completion(result);
        });
    });
    return YES;
}

+ (NSString *)joinedTextFromLines:(NSArray<RCScanTextLine *> *)lines {
    if (!lines.count) return @"";
    double totalH = 0;
    for (RCScanTextLine *line in lines) totalH += MAX(line.normalizedRect.size.height, 0.005);
    double rowTolerance = MAX(0.012, (totalH / lines.count) * 0.55);

    NSArray<RCScanTextLine *> *sorted = [lines sortedArrayUsingComparator:^NSComparisonResult(RCScanTextLine *a, RCScanTextLine *b) {
        double ay = CGRectGetMidY(a.normalizedRect);
        double by = CGRectGetMidY(b.normalizedRect);
        if (fabs(ay - by) > rowTolerance) {
            return ay < by ? NSOrderedAscending : NSOrderedDescending;
        }
        double ax = CGRectGetMinX(a.normalizedRect);
        double bx = CGRectGetMinX(b.normalizedRect);
        if (fabs(ax - bx) < 0.001) return NSOrderedSame;
        return ax < bx ? NSOrderedAscending : NSOrderedDescending;
    }];

    // Group lines on the same visual row with spaces; separate rows with newlines.
    NSMutableArray<NSString *> *rows = [NSMutableArray array];
    NSMutableArray<NSString *> *currentRow = [NSMutableArray array];
    double lastMidY = -1;
    for (RCScanTextLine *line in sorted) {
        NSString *trimmed = [line.text stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if (!trimmed.length) continue;
        double midY = CGRectGetMidY(line.normalizedRect);
        if (currentRow.count && fabs(midY - lastMidY) > rowTolerance) {
            [rows addObject:[currentRow componentsJoinedByString:@" "]];
            [currentRow removeAllObjects];
        }
        if (!currentRow.count) lastMidY = midY;
        [currentRow addObject:trimmed];
    }
    if (currentRow.count) [rows addObject:[currentRow componentsJoinedByString:@" "]];
    return [rows componentsJoinedByString:@"\n"];
}

+ (NSArray<RCScanTextLine *> *)linesIntersectingRect:(CGRect)normalizedRect
                                             inLines:(NSArray<RCScanTextLine *> *)lines {
    CGRect target = CGRectStandardize(normalizedRect);
    NSMutableArray<RCScanTextLine *> *hits = [NSMutableArray array];
    for (RCScanTextLine *line in lines) {
        CGRect inter = CGRectIntersection(line.normalizedRect, target);
        if (!CGRectIsNull(inter) && inter.size.width > 0.003 && inter.size.height > 0.003) {
            [hits addObject:line];
        }
    }
    return hits;
}

@end
