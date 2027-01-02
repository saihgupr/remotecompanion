#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>
#import <CoreVideo/CoreVideo.h>
#import <ImageIO/ImageIO.h>

NS_ASSUME_NONNULL_BEGIN

// One recognized line of text with its normalized bounding box in upright top-left image space ([0..1]).
@interface RCScanTextLine : NSObject
@property (nonatomic, copy) NSString *text;
@property (nonatomic, assign) float confidence;
@property (nonatomic, assign) CGRect normalizedRect;
@end

// On-device Vision OCR engine for RemoteCompanion.app with automatic rc-ocr fallback on iOS 15 ANE failures.
@interface RCScanOCR : NSObject

// Renders `image` upright (EXIF normalized) with its long edge capped to `maxDim` (0 = uncapped).
+ (nullable UIImage *)normalizedImage:(UIImage *)image maxDimension:(CGFloat)maxDim;

+ (CGImagePropertyOrientation)cgOrientationFromImageOrientation:(UIImageOrientation)orientation;

// Runs OCR off the main thread. Completion is always invoked on the main queue.
+ (void)recognizeInImage:(UIImage *)image
                accurate:(BOOL)accurate
      languageCorrection:(BOOL)languageCorrection
              completion:(void (^)(NSArray<RCScanTextLine *> * _Nullable lines, NSError * _Nullable error))completion;

// Lightweight Fast-mode OCR for live camera frames. Returns NO immediately if a frame is already in flight.
// Completion is invoked on the main queue when accepted.
+ (BOOL)recognizeLivePixelBuffer:(CVPixelBufferRef)pixelBuffer
                     orientation:(CGImagePropertyOrientation)orientation
              languageCorrection:(BOOL)languageCorrection
                      completion:(void (^)(NSArray<RCScanTextLine *> * _Nullable lines))completion;

// Joins lines top-to-bottom, left-to-right within each row, one line per row.
+ (NSString *)joinedTextFromLines:(NSArray<RCScanTextLine *> *)lines;

// Returns lines intersecting `normalizedRect` (in top-left [0..1] image coordinates).
+ (NSArray<RCScanTextLine *> *)linesIntersectingRect:(CGRect)normalizedRect
                                             inLines:(NSArray<RCScanTextLine *> *)lines;

@end

NS_ASSUME_NONNULL_END
