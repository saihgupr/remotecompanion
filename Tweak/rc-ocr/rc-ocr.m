// rc-ocr IMAGE [fast] [--correct] [--orient N|auto] [--max-dim PX]:
// every line of text Vision finds in IMAGE, one per line:
//   X<TAB>Y<TAB>WIDTH<TAB>HEIGHT<TAB>CONFIDENCE<TAB>TEXT
// in the image's oriented pixels, from its top left. Exit 0 when read (even with no text), 1 on an
// error (printed to stderr), 2 for wrong arguments. RemoteCompanion runs it from SpringBoard where
// the careful read fails there (iOS 15): this separate process is allowed what it needs.
#import <Foundation/Foundation.h>
#import <Vision/Vision.h>
#import <ImageIO/ImageIO.h>
#import <CoreVideo/CoreVideo.h>
#import <string.h>
#import <stdlib.h>

static CGImagePropertyOrientation rc_image_orientation(CGImageSourceRef src) {
    if (!src) return kCGImagePropertyOrientationUp;
    CFDictionaryRef props = CGImageSourceCopyPropertiesAtIndex(src, 0, NULL);
    if (!props) return kCGImagePropertyOrientationUp;
    NSNumber *num = (__bridge NSNumber *)CFDictionaryGetValue(props, kCGImagePropertyOrientation);
    int val = num ? num.intValue : 1;
    CFRelease(props);
    return (val >= 1 && val <= 8) ? (CGImagePropertyOrientation)val : kCGImagePropertyOrientationUp;
}

int main(int argc, char *argv[]) {
    @autoreleasepool {
        if (argc < 2) {
            fprintf(stderr, "Usage: rc-ocr IMAGE [fast] [--correct] [--orient N|auto] [--max-dim PX]\n");
            return 2;
        }
        const char *imagePath = argv[1];
        BOOL fast = NO;
        BOOL correct = NO;
        BOOL autoOrient = NO;
        int explicitOrient = 1;
        size_t maxDim = 0;

        for (int i = 2; i < argc; i++) {
            if (!strcmp(argv[i], "fast")) {
                fast = YES;
            } else if (!strcmp(argv[i], "--correct")) {
                correct = YES;
            } else if (!strcmp(argv[i], "--orient") && i + 1 < argc) {
                const char *val = argv[++i];
                if (!strcmp(val, "auto")) {
                    autoOrient = YES;
                } else {
                    int n = atoi(val);
                    if (n < 1 || n > 8) {
                        fprintf(stderr, "Invalid --orient value (expected 1..8 or auto)\n");
                        return 2;
                    }
                    explicitOrient = n;
                }
            } else if (!strcmp(argv[i], "--max-dim") && i + 1 < argc) {
                long m = atol(argv[++i]);
                if (m <= 0) {
                    fprintf(stderr, "Invalid --max-dim value\n");
                    return 2;
                }
                maxDim = (size_t)m;
            } else {
                fprintf(stderr, "Usage: rc-ocr IMAGE [fast] [--correct] [--orient N|auto] [--max-dim PX]\n");
                return 2;
            }
        }

        NSData *data = [NSData dataWithContentsOfFile:@(imagePath)];
        CGImageSourceRef src = data ? CGImageSourceCreateWithData((__bridge CFDataRef)data, NULL) : NULL;
        CGImagePropertyOrientation orient = autoOrient ? rc_image_orientation(src) : (CGImagePropertyOrientation)explicitOrient;
        CGImageRef img = src ? CGImageSourceCreateImageAtIndex(src, 0, NULL) : NULL;
        if (src) CFRelease(src);
        if (!img) { fprintf(stderr, "Can't read the image %s\n", imagePath); return 1; }

        size_t srcW = CGImageGetWidth(img), srcH = CGImageGetHeight(img);
        size_t drawW = srcW, drawH = srcH;
        if (maxDim > 0 && (srcW > maxDim || srcH > maxDim)) {
            double scale = (double)maxDim / (double)(srcW > srcH ? srcW : srcH);
            drawW = (size_t)(srcW * scale + 0.5);
            drawH = (size_t)(srcH * scale + 0.5);
        }
        size_t W = drawW & ~(size_t)1; // Vision wants an even width
        size_t H = drawH;
        if (W < 2 || H < 2) {
            CGImageRelease(img);
            fprintf(stderr, "Image is too small\n");
            return 1;
        }

        // Drawn into a BGRA pixel buffer, which Vision takes as it is
        CVPixelBufferRef pb = NULL;
        if (CVPixelBufferCreate(NULL, W, H, kCVPixelFormatType_32BGRA, NULL, &pb) != kCVReturnSuccess || !pb) {
            CGImageRelease(img);
            fprintf(stderr, "Can't make a pixel buffer\n");
            return 1;
        }
        CVPixelBufferLockBaseAddress(pb, 0);
        CGColorSpaceRef rgb = CGColorSpaceCreateDeviceRGB();
        CGContextRef cx = CGBitmapContextCreate(CVPixelBufferGetBaseAddress(pb), W, H, 8, CVPixelBufferGetBytesPerRow(pb), rgb,
                                                kCGImageAlphaPremultipliedFirst | kCGBitmapByteOrder32Little);
        CGColorSpaceRelease(rgb);
        if (!cx) {
            CVPixelBufferUnlockBaseAddress(pb, 0);
            CVPixelBufferRelease(pb);
            CGImageRelease(img);
            fprintf(stderr, "Can't create bitmap context\n");
            return 1;
        }
        CGContextSetInterpolationQuality(cx, kCGInterpolationHigh);
        CGContextDrawImage(cx, CGRectMake(0, 0, drawW, drawH), img);
        CGContextRelease(cx);
        CVPixelBufferUnlockBaseAddress(pb, 0);
        CGImageRelease(img);

        VNRecognizeTextRequest *req = [VNRecognizeTextRequest new];
        req.recognitionLevel = fast ? VNRequestTextRecognitionLevelFast : VNRequestTextRecognitionLevelAccurate;
        req.usesLanguageCorrection = correct;
        if (correct) {
            if (@available(iOS 16.0, *)) {
                req.revision = VNRecognizeTextRequestRevision3;
                if ([req respondsToSelector:@selector(setAutomaticallyDetectsLanguage:)]) {
                    req.automaticallyDetectsLanguage = YES;
                }
            }
        }
        VNImageRequestHandler *handler = [[VNImageRequestHandler alloc] initWithCVPixelBuffer:pb orientation:orient options:@{}];
        NSError *err = nil;
        [handler performRequests:@[req] error:&err];
        CVPixelBufferRelease(pb);
        if (err) { fprintf(stderr, "%s\n", err.localizedDescription.UTF8String); return 1; }

        // Vision returns bounding boxes in upright (oriented) space, so swap W/H for 90°/270° EXIF orientations.
        BOOL swapped = (orient == kCGImagePropertyOrientationLeft ||
                        orient == kCGImagePropertyOrientationRight ||
                        orient == kCGImagePropertyOrientationLeftMirrored ||
                        orient == kCGImagePropertyOrientationRightMirrored);
        double outW = swapped ? (double)H : (double)W;
        double outH = swapped ? (double)W : (double)H;

        for (VNRecognizedTextObservation *obs in req.results) {
            VNRecognizedText *best = [obs topCandidates:1].firstObject;
            if (!best) continue;
            CGRect b = obs.boundingBox; // normalized, from the bottom left
            NSString *text = [[best.string componentsSeparatedByCharactersInSet:[NSCharacterSet controlCharacterSet]] componentsJoinedByString:@" "];
            printf("%.1f\t%.1f\t%.1f\t%.1f\t%.2f\t%s\n", b.origin.x * outW, (1 - b.origin.y - b.size.height) * outH,
                   b.size.width * outW, b.size.height * outH, best.confidence, text.UTF8String);
        }
        return 0;
    }
}
