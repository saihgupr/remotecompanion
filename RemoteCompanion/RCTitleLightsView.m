#import "RCTitleLightsView.h"
#import <CoreText/CoreText.h>
#import <QuartzCore/QuartzCore.h>

// One bulb image per colour. The image holds the halo as well as the glass, so each bulb is a
// single layer: the twinkle fades the whole thing, the way a filament and its glow dim together.
static const CGFloat RCBulbImageSide = 16.0;
static const CGFloat RCBulbBaseCenterY = 5.35;
static const NSInteger RCBulbPaletteLength = 10;

// Warm white most of the time, with the festive colours spaced between: a strand of nothing but
// deep reds and greens reads as a toy, and the warm bulbs are what make it look lit.
static UIColor *RCBulbColorForIndex(NSInteger index) {
    switch ((index % RCBulbPaletteLength + RCBulbPaletteLength) % RCBulbPaletteLength) {
        case 0:  return [UIColor colorWithRed:1.00 green:0.82 blue:0.52 alpha:1.0]; // warm white
        case 1:  return [UIColor colorWithRed:1.00 green:0.82 blue:0.52 alpha:1.0];
        case 2:  return [UIColor colorWithRed:1.00 green:0.45 blue:0.42 alpha:1.0]; // soft red
        case 3:  return [UIColor colorWithRed:1.00 green:0.82 blue:0.52 alpha:1.0];
        case 4:  return [UIColor colorWithRed:1.00 green:0.82 blue:0.52 alpha:1.0];
        case 5:  return [UIColor colorWithRed:0.44 green:0.86 blue:0.56 alpha:1.0]; // soft green
        case 6:  return [UIColor colorWithRed:1.00 green:0.82 blue:0.52 alpha:1.0];
        case 7:  return [UIColor colorWithRed:1.00 green:0.78 blue:0.40 alpha:1.0]; // gold
        case 8:  return [UIColor colorWithRed:1.00 green:0.82 blue:0.52 alpha:1.0];
        default: return [UIColor colorWithRed:0.62 green:0.86 blue:1.00 alpha:1.0]; // ice blue
    }
}

// A soft bloom with a long, even falloff. More stops than the obvious three keep the halo
// smooth when it is drawn large, which is what makes the bulb look lit rather than painted.
static void RCDrawBulbGlow(CGContextRef ctx, CGPoint center, CGFloat radius,
                           CGFloat r, CGFloat g, CGFloat b) {
    const CGFloat locations[] = {0.0, 0.22, 0.45, 0.72, 1.0};
    const CGFloat alphas[] = {0.62, 0.42, 0.24, 0.09, 0.0};
    CGFloat components[20];
    for (int i = 0; i < 5; i++) {
        components[i * 4 + 0] = r;
        components[i * 4 + 1] = g;
        components[i * 4 + 2] = b;
        components[i * 4 + 3] = alphas[i];
    }
    CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
    CGGradientRef gradient = CGGradientCreateWithColorComponents(space, components, locations, 5);
    CGContextDrawRadialGradient(ctx, gradient, center, 0, center, radius, 0);
    CGGradientRelease(gradient);
    CGColorSpaceRelease(space);
}

// A soft coloured halo around a small glass bulb, with a highlight and a dark socket. Built
// once per colour and kept: the strand may be hung and taken down many times in one session.
// A single mini light: a ribbed metal base at the anchor, a short neck, and a small glass
// teardrop with a lit filament and a highlight. The halo is part of the image, so the glow
// fades smoothly instead of stopping at the glass.
static UIImage *RCBulbImage(UIColor *color, CGFloat screenScale) {
    static NSMutableDictionary<NSString *, UIImage *> *cache;
    static dispatch_once_t once;
    dispatch_once(&once, ^{ cache = [NSMutableDictionary dictionary]; });

    CGFloat r = 0, g = 0, b = 0, a = 0;
    [color getRed:&r green:&g blue:&b alpha:&a];
    // Twice the screen's density, so the glass, filament and halo stay smooth on a 3x display
    CGFloat renderScale = MAX(screenScale * 2.0, 4.0);
    NSString *key = [NSString stringWithFormat:@"%.2f-%.2f-%.2f-%.0f", r, g, b, round(renderScale * 100)];
    UIImage *cached = cache[key];
    if (cached) return cached;

    UIGraphicsImageRendererFormat *format = [UIGraphicsImageRendererFormat defaultFormat];
    format.opaque = NO;
    format.scale = renderScale;
    UIGraphicsImageRenderer *renderer =
        [[UIGraphicsImageRenderer alloc] initWithSize:CGSizeMake(RCBulbImageSide, RCBulbImageSide)
                                               format:format];

    UIImage *image = [renderer imageWithActions:^(UIGraphicsImageRendererContext *context) {
        CGContextRef ctx = context.CGContext;

        RCDrawBulbGlow(ctx, CGPointMake(8.0, 10.6), 5.6, r, g, b);

        // The glass: a small flame, narrow at the neck and pointed at the tip, like a mini light.
        UIBezierPath *glass = [UIBezierPath bezierPath];
        [glass moveToPoint:CGPointMake(7.30, 7.30)];
        [glass addCurveToPoint:CGPointMake(6.45, 9.90)
                controlPoint1:CGPointMake(6.80, 7.90) controlPoint2:CGPointMake(6.45, 8.80)];
        [glass addCurveToPoint:CGPointMake(7.72, 13.35)
                controlPoint1:CGPointMake(6.45, 11.40) controlPoint2:CGPointMake(6.90, 12.90)];
        [glass addCurveToPoint:CGPointMake(8.00, 13.90)
                controlPoint1:CGPointMake(7.86, 13.60) controlPoint2:CGPointMake(7.96, 14.05)];
        [glass addCurveToPoint:CGPointMake(8.28, 13.35)
                controlPoint1:CGPointMake(8.04, 14.05) controlPoint2:CGPointMake(8.14, 13.60)];
        [glass addCurveToPoint:CGPointMake(9.55, 9.90)
                controlPoint1:CGPointMake(9.10, 12.90) controlPoint2:CGPointMake(9.55, 11.40)];
        [glass addCurveToPoint:CGPointMake(8.70, 7.30)
                controlPoint1:CGPointMake(9.55, 8.80) controlPoint2:CGPointMake(9.20, 7.90)];
        [glass closePath];

        CGContextSaveGState(ctx);
        CGContextAddPath(ctx, glass.CGPath);
        CGContextClip(ctx);

        const CGFloat bodyLocations[] = {0.0, 0.42, 1.0};
        CGFloat bodyComponents[12] = {
            r + (1 - r) * 0.35, g + (1 - g) * 0.35, b + (1 - b) * 0.35, 1.0,
            r, g, b, 1.0,
            r * 0.62, g * 0.62, b * 0.62, 1.0
        };
        CGColorSpaceRef space = CGColorSpaceCreateDeviceRGB();
        CGGradientRef body = CGGradientCreateWithColorComponents(space, bodyComponents, bodyLocations, 3);
        CGContextDrawRadialGradient(ctx, body, CGPointMake(8.0, 10.5), 0,
                                    CGPointMake(8.0, 10.5), 3.4, 0);
        CGGradientRelease(body);

        // A small hot spot where the filament sits, so the glass looks lit from inside.
        CGFloat coreComponents[8] = {
            1.0, 0.98, 0.92, 0.60,
            1.0, 0.98, 0.92, 0.0
        };
        const CGFloat coreLocations[] = {0.0, 1.0};
        CGGradientRef core = CGGradientCreateWithColorComponents(space, coreComponents, coreLocations, 2);
        CGContextDrawRadialGradient(ctx, core, CGPointMake(8.0, 10.6), 0,
                                    CGPointMake(8.0, 10.6), 1.8, 0);
        CGGradientRelease(core);
        CGColorSpaceRelease(space);

        // The filament: two legs with a small zigzag coil between them.
        CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithRed:1.0 green:0.99 blue:0.94 alpha:0.98].CGColor);
        CGContextSetLineWidth(ctx, 0.34);
        CGContextSetLineCap(ctx, kCGLineCapRound);
        CGContextMoveToPoint(ctx, 7.65, 7.40);
        CGContextAddLineToPoint(ctx, 7.65, 9.75);
        for (int i = 0; i < 4; i++) {
            CGContextAddLineToPoint(ctx, (i % 2 == 0) ? 8.35 : 7.65, 9.75 + (i + 1) * 0.32);
        }
        CGContextAddLineToPoint(ctx, 8.35, 7.40);
        CGContextStrokePath(ctx);

        // A slim highlight down the left side of the glass.
        CGContextSetFillColorWithColor(ctx, [UIColor colorWithWhite:1.0 alpha:0.66].CGColor);
        CGContextFillEllipseInRect(ctx, CGRectMake(6.90, 8.50, 0.5, 1.9));
        CGContextRestoreGState(ctx);

        CGContextSetStrokeColorWithColor(ctx, [[color colorWithAlphaComponent:0.9] CGColor]);
        CGContextSetLineWidth(ctx, 0.3);
        CGContextAddPath(ctx, glass.CGPath);
        CGContextStrokePath(ctx);

        // The coloured collar between glass and base.
        UIBezierPath *collar = [UIBezierPath bezierPathWithRoundedRect:CGRectMake(7.25, 6.35, 1.5, 1.1)
                                                             cornerRadius:0.3];
        CGContextSetFillColorWithColor(ctx, [[color colorWithAlphaComponent:0.65] CGColor]);
        CGContextAddPath(ctx, collar.CGPath);
        CGContextFillPath(ctx);

        // The brass screw base, wider than the neck, with its ridges.
        CGRect baseRect = CGRectMake(6.60, 3.95, 2.8, 2.45);
        UIBezierPath *base = [UIBezierPath bezierPathWithRoundedRect:baseRect cornerRadius:0.55];
        CGContextSaveGState(ctx);
        CGContextAddPath(ctx, base.CGPath);
        CGContextClip(ctx);
        const CGFloat metalLocations[] = {0.0, 0.32, 0.62, 1.0};
        CGFloat metalComponents[16] = {
            0.72, 0.60, 0.38, 1.0,
            0.92, 0.79, 0.52, 1.0,
            0.52, 0.42, 0.27, 1.0,
            0.28, 0.22, 0.14, 1.0
        };
        CGColorSpaceRef metalSpace = CGColorSpaceCreateDeviceRGB();
        CGGradientRef metal = CGGradientCreateWithColorComponents(metalSpace, metalComponents, metalLocations, 4);
        CGContextDrawLinearGradient(ctx, metal, CGPointMake(6.60, 3.95), CGPointMake(6.60, 6.40), 0);
        CGGradientRelease(metal);
        CGColorSpaceRelease(metalSpace);
        CGContextRestoreGState(ctx);

        CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:0.16 alpha:0.75].CGColor);
        CGContextSetLineWidth(ctx, 0.4);
        for (int i = 0; i < 3; i++) {
            CGFloat y = 4.60 + i * 0.55;
            CGContextMoveToPoint(ctx, 6.8, y);
            CGContextAddLineToPoint(ctx, 9.2, y);
        }
        CGContextStrokePath(ctx);

        CGContextSetStrokeColorWithColor(ctx, [UIColor colorWithWhite:0.14 alpha:0.6].CGColor);
        CGContextSetLineWidth(ctx, 0.28);
        CGContextAddPath(ctx, base.CGPath);
        CGContextStrokePath(ctx);

    }];

    cache[key] = image;
    return image;
}

#pragma mark - The letters' outlines

// Read the actual glyph bounds so the loose strand scales to the rendered title, not the full label.
static CGPathRef RCCreateTextOutlinePath(UILabel *label) {
    NSString *text = label.text;
    UIFont *font = label.font ?: [UIFont boldSystemFontOfSize:34.0];
    if (text.length == 0 || !font) return NULL;

    CGRect textRect = [label textRectForBounds:label.bounds limitedToNumberOfLines:1];
    if (CGRectIsEmpty(textRect) || CGRectGetHeight(textRect) < 1.0) {
        textRect = CGRectMake(0, 0, CGRectGetWidth(label.bounds), font.lineHeight);
    }

    CTFontRef ctFont = CTFontCreateWithFontDescriptor((__bridge CTFontDescriptorRef)font.fontDescriptor,
                                                      font.pointSize, NULL);
    if (!ctFont) return NULL;

    NSAttributedString *attributed = [[NSAttributedString alloc] initWithString:text
                                                                     attributes:@{NSFontAttributeName: font}];
    CTLineRef line = CTLineCreateWithAttributedString((__bridge CFAttributedStringRef)attributed);
    if (!line) {
        CFRelease(ctFont);
        return NULL;
    }

    CGMutablePathRef outline = CGPathCreateMutable();
    CGFloat baseline = CGRectGetMinY(textRect) + font.ascender;
    CGFloat originX = CGRectGetMinX(textRect);

    CFArrayRef runs = CTLineGetGlyphRuns(line);
    for (CFIndex runIndex = 0; runIndex < CFArrayGetCount(runs); runIndex++) {
        CTRunRef run = (CTRunRef)CFArrayGetValueAtIndex(runs, runIndex);
        CFIndex glyphCount = CTRunGetGlyphCount(run);
        if (glyphCount <= 0) continue;

        CGGlyph *glyphs = malloc(sizeof(CGGlyph) * (size_t)glyphCount);
        CGPoint *positions = malloc(sizeof(CGPoint) * (size_t)glyphCount);
        if (!glyphs || !positions) {
            free(glyphs);
            free(positions);
            continue;
        }
        CTRunGetGlyphs(run, CFRangeMake(0, 0), glyphs);
        CTRunGetPositions(run, CFRangeMake(0, 0), positions);

        for (CFIndex i = 0; i < glyphCount; i++) {
            CGPathRef glyphPath = CTFontCreatePathForGlyph(ctFont, glyphs[i], NULL);
            if (!glyphPath) continue;

            // Glyph space is y-up from the baseline; the label's is y-down from its top.
            CGAffineTransform place = CGAffineTransformMake(1, 0, 0, -1,
                                                            originX + positions[i].x,
                                                            baseline - positions[i].y);
            CGPathRef placed = CGPathCreateCopyByTransformingPath(glyphPath, &place);
            if (placed) {
                CGPathAddPath(outline, NULL, placed);
                CGPathRelease(placed);
            }
            CGPathRelease(glyphPath);
        }
        free(glyphs);
        free(positions);
    }

    CFRelease(line);
    CFRelease(ctFont);

    if (CGPathIsEmpty(outline)) {
        CGPathRelease(outline);
        return NULL;
    }
    return outline;
}

// Turns curves into short straight steps, so bulbs can be spaced evenly by arc length.
static void RCAppendQuad(NSMutableArray<NSValue *> *points, CGPoint p0, CGPoint c, CGPoint p1) {
    CGFloat approx = hypot(p0.x - c.x, p0.y - c.y) + hypot(p1.x - c.x, p1.y - c.y);
    NSInteger steps = MAX(2, (NSInteger)ceil(approx / 1.5));
    for (NSInteger i = 1; i <= steps; i++) {
        CGFloat t = (CGFloat)i / (CGFloat)steps;
        CGFloat mt = 1.0 - t;
        [points addObject:[NSValue valueWithCGPoint:CGPointMake(mt * mt * p0.x + 2 * mt * t * c.x + t * t * p1.x,
                                                               mt * mt * p0.y + 2 * mt * t * c.y + t * t * p1.y)]];
    }
}

static void RCAppendCubic(NSMutableArray<NSValue *> *points, CGPoint p0, CGPoint c1, CGPoint c2, CGPoint p1) {
    CGFloat approx = hypot(p0.x - c1.x, p0.y - c1.y)
                   + hypot(c1.x - c2.x, c1.y - c2.y)
                   + hypot(c2.x - p1.x, c2.y - p1.y);
    NSInteger steps = MAX(2, (NSInteger)ceil(approx / 1.5));
    for (NSInteger i = 1; i <= steps; i++) {
        CGFloat t = (CGFloat)i / (CGFloat)steps;
        CGFloat mt = 1.0 - t;
        CGFloat x = mt * mt * mt * p0.x + 3 * mt * mt * t * c1.x + 3 * mt * t * t * c2.x + t * t * t * p1.x;
        CGFloat y = mt * mt * mt * p0.y + 3 * mt * mt * t * c1.y + 3 * mt * t * t * c2.y + t * t * t * p1.y;
        [points addObject:[NSValue valueWithCGPoint:CGPointMake(x, y)]];
    }
}

@interface RCPathFlattener : NSObject
@property (nonatomic, strong) NSMutableArray<NSMutableArray<NSValue *> *> *contours;
@property (nonatomic, strong) NSMutableArray<NSValue *> *current;
@property (nonatomic, assign) CGPoint startPoint;
@property (nonatomic, assign) CGPoint point;
- (void)appendElement:(const CGPathElement *)element;
- (void)finish;
@end

@implementation RCPathFlattener

- (instancetype)init {
    self = [super init];
    if (self) _contours = [NSMutableArray array];
    return self;
}

- (void)appendElement:(const CGPathElement *)element {
    const CGPoint *p = element->points;
    switch (element->type) {
        case kCGPathElementMoveToPoint:
            [self finish];
            self.current = [NSMutableArray array];
            self.startPoint = p[0];
            self.point = p[0];
            [self.current addObject:[NSValue valueWithCGPoint:p[0]]];
            break;
        case kCGPathElementAddLineToPoint:
            if (!self.current) break;
            [self.current addObject:[NSValue valueWithCGPoint:p[0]]];
            self.point = p[0];
            break;
        case kCGPathElementAddQuadCurveToPoint:
            if (!self.current) break;
            RCAppendQuad(self.current, self.point, p[0], p[1]);
            self.point = p[1];
            break;
        case kCGPathElementAddCurveToPoint:
            if (!self.current) break;
            RCAppendCubic(self.current, self.point, p[0], p[1], p[2]);
            self.point = p[2];
            break;
        case kCGPathElementCloseSubpath:
            if (!self.current) break;
            [self.current addObject:[NSValue valueWithCGPoint:self.startPoint]];
            [self finish];
            break;
        default:
            break;
    }
}

- (void)finish {
    if (self.current.count >= 2) [self.contours addObject:self.current];
    self.current = nil;
}

@end

static void RCFlattenCallback(void *info, const CGPathElement *element) {
    [(__bridge RCPathFlattener *)info appendElement:element];
}

// A glyph's hole (the inside of an o, e, p...) is a contour inside another one. Leaving the
// holes out keeps the word readable and the strand to one line per letter.
static BOOL RCPointInPolygon(CGPoint point, NSArray<NSValue *> *polygon) {
    NSUInteger count = polygon.count;
    if (count < 3) return NO;
    BOOL inside = NO;
    for (NSUInteger i = 0, j = count - 1; i < count; j = i++) {
        CGPoint a = polygon[i].CGPointValue;
        CGPoint b = polygon[j].CGPointValue;
        if (((a.y > point.y) != (b.y > point.y)) &&
            (point.x < (b.x - a.x) * (point.y - a.y) / (b.y - a.y) + a.x)) {
            inside = !inside;
        }
    }
    return inside;
}

static NSArray<NSArray<NSValue *> *> *RCOuterContours(NSArray<NSArray<NSValue *> *> *contours) {
    NSMutableArray<NSArray<NSValue *> *> *outer = [NSMutableArray array];
    for (NSUInteger i = 0; i < contours.count; i++) {
        NSArray<NSValue *> *contour = contours[i];
        if (contour.count < 4) continue;
        CGPoint first = contour.firstObject.CGPointValue;
        BOOL contained = NO;
        for (NSUInteger j = 0; j < contours.count; j++) {
            if (i == j) continue;
            if (RCPointInPolygon(first, contours[j])) {
                contained = YES;
                break;
            }
        }
        if (!contained) [outer addObject:contour];
    }
    return outer;
}

static CGRect RCBoundsForContours(NSArray<NSArray<NSValue *> *> *contours) {
    CGFloat minX = CGFLOAT_MAX, minY = CGFLOAT_MAX;
    CGFloat maxX = -CGFLOAT_MAX, maxY = -CGFLOAT_MAX;
    for (NSArray<NSValue *> *contour in contours) {
        for (NSValue *value in contour) {
            CGPoint point = value.CGPointValue;
            minX = MIN(minX, point.x);
            minY = MIN(minY, point.y);
            maxX = MAX(maxX, point.x);
            maxY = MAX(maxY, point.y);
        }
    }
    if (minX == CGFLOAT_MAX || maxX <= minX || maxY <= minY) return CGRectNull;
    return CGRectMake(minX, minY, maxX - minX, maxY - minY);
}

// A loose loop around the word reads as one real strand, unlike a wire tracing each glyph.
// Its small asymmetries and sags are scaled from the title so short and long titles both fit.
static NSArray<NSValue *> *RCWrappedTitleContour(CGRect textBounds) {
    if (CGRectIsNull(textBounds) || CGRectIsEmpty(textBounds)) return @[];

    CGFloat textHeight = CGRectGetHeight(textBounds);
    CGFloat padX = MIN(9.0, MAX(5.0, textHeight * 0.16));
    CGFloat padY = MIN(6.0, MAX(3.0, textHeight * 0.10));
    CGFloat left = CGRectGetMinX(textBounds) - padX;
    CGFloat right = CGRectGetMaxX(textBounds) + padX;
    CGFloat top = CGRectGetMinY(textBounds) - padY;
    CGFloat bottom = CGRectGetMaxY(textBounds) + padY;
    CGFloat width = right - left;
    CGFloat height = bottom - top;
    CGFloat corner = MIN(8.0, height * 0.28);
    CGFloat middleY = top + height * 0.52;

    CGMutablePathRef path = CGPathCreateMutable();
    CGPathMoveToPoint(path, NULL, left, middleY);
    CGPathAddCurveToPoint(path, NULL,
                          left - corner * 0.55, middleY - height * 0.28,
                          left + corner * 0.12, top + corner * 0.18,
                          left + corner * 0.95, top + corner * 0.42);
    CGPathAddCurveToPoint(path, NULL,
                          left + width * 0.28, top - corner * 0.18,
                          left + width * 0.34, top + corner * 0.98,
                          left + width * 0.51, top + corner * 0.62);
    CGPathAddCurveToPoint(path, NULL,
                          left + width * 0.69, top + corner * 0.22,
                          left + width * 0.76, top - corner * 0.30,
                          right - corner * 0.45, top + corner * 0.46);
    CGPathAddCurveToPoint(path, NULL,
                          right + corner * 0.42, top + height * 0.30,
                          right + corner * 0.12, bottom - height * 0.25,
                          right - corner * 0.08, bottom - corner * 0.32);
    CGPathAddCurveToPoint(path, NULL,
                          left + width * 0.76, bottom + corner * 0.18,
                          left + width * 0.66, bottom + corner * 0.92,
                          left + width * 0.48, bottom + corner * 0.62);
    CGPathAddCurveToPoint(path, NULL,
                          left + width * 0.30, bottom + corner * 0.24,
                          left + width * 0.22, bottom + corner * 0.82,
                          left + corner * 0.62, bottom - corner * 0.12);
    CGPathAddCurveToPoint(path, NULL,
                          left - corner * 0.45, top + height * 0.72,
                          left + corner * 0.08, top + height * 0.34,
                          left, middleY);
    CGPathCloseSubpath(path);

    RCPathFlattener *flattener = [[RCPathFlattener alloc] init];
    CGPathApply(path, (__bridge void *)flattener, RCFlattenCallback);
    CGPathRelease(path);
    [flattener finish];
    return flattener.contours.firstObject ?: @[];
}

// Walks a contour and calls back every `spacing` points, starting half a step in so the bulbs
// do not bunch at the path's first corner.
static void RCEnumerateAlongContour(NSArray<NSValue *> *contour, CGFloat spacing, BOOL hangOutward,
                                    void (^emit)(CGPoint point, CGPoint baseDirection)) {
    NSUInteger count = contour.count;
    if (count < 2) return;

    CGFloat total = 0;
    for (NSUInteger i = 1; i < count; i++) {
        CGPoint a = contour[i - 1].CGPointValue;
        CGPoint b = contour[i].CGPointValue;
        total += hypot(b.x - a.x, b.y - a.y);
    }
    if (total < 2.0) return;

    NSInteger bulbs = MAX(1, (NSInteger)lround(total / spacing));
    CGFloat step = total / (CGFloat)bulbs;
    CGFloat next = step * 0.5;
    CGFloat walked = 0;
    NSInteger bulbIndex = 0;

    for (NSUInteger i = 1; i < count && next <= total; i++) {
        CGPoint a = contour[i - 1].CGPointValue;
        CGPoint b = contour[i].CGPointValue;
        CGFloat dx = b.x - a.x, dy = b.y - a.y;
        CGFloat seg = hypot(dx, dy);
        CGFloat jitter = 1.8 * sin((bulbIndex + 1) * 2.39996323);
        CGFloat target = next + jitter;
        while (target <= walked + seg && target <= total) {
            CGFloat t = seg > 0.0001 ? MAX(0, (target - walked) / seg) : 0;
            CGFloat ux = seg > 0.0001 ? dx / seg : 1, uy = seg > 0.0001 ? dy / seg : 0;
            CGFloat px = a.x + dx * t, py = a.y + dy * t;
            // Which side of the strand is outside the wrapped title
            CGFloat nx = uy, ny = -ux;
            if (RCPointInPolygon(CGPointMake(px + nx * 2.4, py + ny * 2.4), contour)) {
                nx = -nx;
                ny = -ny;
            }
            // The base sits on the wire; the glass points along the base's opposite side
            CGPoint baseDirection = hangOutward ? CGPointMake(-nx, -ny) : CGPointMake(nx, ny);
            emit(CGPointMake(px, py), baseDirection);
            bulbIndex++;
            next += step + 1.8 * sin((bulbIndex + 1) * 2.39996323);
            jitter = 1.8 * sin((bulbIndex + 1) * 2.39996323);
            target = next + jitter;
        }
        walked += seg;
    }
}

#pragma mark - View

@interface RCTitleLightsView ()
@property (nonatomic, weak) UILabel *titleLabel;
@property (nonatomic, strong) CAShapeLayer *wireLayer;
@property (nonatomic, strong) NSMutableArray<CALayer *> *bulbLayers;
@property (nonatomic, assign) BOOL reduceMotion;
@end

@implementation RCTitleLightsView

- (instancetype)initWithFrame:(CGRect)frame {
    self = [super initWithFrame:frame];
    if (self) {
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.isAccessibilityElement = NO;
        self.accessibilityElementsHidden = YES;
        self.clipsToBounds = NO;
        self.layer.masksToBounds = NO;
        _bulbLayers = [NSMutableArray array];
        _reduceMotion = UIAccessibilityIsReduceMotionEnabled();

        _wireLayer = [CAShapeLayer layer];
        _wireLayer.fillColor = [UIColor clearColor].CGColor;
        _wireLayer.lineWidth = 1.1;
        _wireLayer.lineJoin = kCALineJoinRound;
        _wireLayer.lineCap = kCALineCapRound;
        _wireLayer.strokeColor = [self wireColor].CGColor;
        _wireLayer.shadowColor = [UIColor blackColor].CGColor;
        _wireLayer.shadowOpacity = 0.22;
        _wireLayer.shadowRadius = 1.2;
        _wireLayer.shadowOffset = CGSizeMake(0, 1);
        [self.layer addSublayer:_wireLayer];

        [[NSNotificationCenter defaultCenter] addObserver:self
                                                 selector:@selector(reduceMotionChanged:)
                                                     name:UIAccessibilityReduceMotionStatusDidChangeNotification
                                                   object:nil];
    }
    return self;
}

- (void)dealloc {
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

- (void)attachToLabel:(UILabel *)label {
    if (self.titleLabel == label && CGRectEqualToRect(self.frame, label.bounds)) return;
    self.titleLabel = label;
    if (label) self.frame = label.bounds;
    [self setNeedsLayout];
}

#pragma mark - Appearance

- (UIColor *)wireColor {
    return [UIColor colorWithDynamicProvider:^UIColor *(UITraitCollection *traitCollection) {
        if (traitCollection.userInterfaceStyle == UIUserInterfaceStyleDark) {
            return [UIColor colorWithRed:0.40 green:0.62 blue:0.44 alpha:0.78];
        }
        return [UIColor colorWithRed:0.12 green:0.32 blue:0.17 alpha:0.74];
    }];
}

- (void)traitCollectionDidChange:(UITraitCollection *)previousTraitCollection {
    [super traitCollectionDidChange:previousTraitCollection];
    if (!previousTraitCollection) return;
    if (@available(iOS 13.0, *)) {
        if (![self.traitCollection hasDifferentColorAppearanceComparedToTraitCollection:previousTraitCollection]) return;
    }
    self.wireLayer.strokeColor = [self wireColor].CGColor;
    [self setNeedsLayout];   // the bulb images are made for the screen's scale
}

- (void)reduceMotionChanged:(NSNotification *)note {
    self.reduceMotion = UIAccessibilityIsReduceMotionEnabled();
    [self setNeedsLayout];
}

#pragma mark - Drawing

- (NSArray<NSArray<NSValue *> *> *)contoursForLabel:(UILabel *)label {
    CGPathRef outline = RCCreateTextOutlinePath(label);
    if (!outline) return @[];

    RCPathFlattener *flattener = [[RCPathFlattener alloc] init];
    CGPathApply(outline, (__bridge void *)flattener, RCFlattenCallback);
    CGPathRelease(outline);
    [flattener finish];

    CGRect textBounds = RCBoundsForContours(RCOuterContours(flattener.contours));
    NSArray<NSValue *> *strand = RCWrappedTitleContour(textBounds);
    return strand.count >= 2 ? @[strand] : @[];
}

// If the letters cannot be read (no text, an odd font), a single strand across the top still
// leaves the title decorated instead of bare.
- (NSArray<NSArray<NSValue *> *> *)fallbackContours {
    CGFloat width = CGRectGetWidth(self.bounds);
    CGFloat height = CGRectGetHeight(self.bounds);
    if (width < 40.0 || height < 8.0) return @[];

    CGFloat y = MIN(6.0, height * 0.2);
    CGFloat sag = MIN(4.0, width * 0.02);
    CGFloat left = 5.0, right = width - 5.0;
    NSMutableArray<NSValue *> *points = [NSMutableArray array];
    for (NSInteger i = 0; i <= 40; i++) {
        CGFloat t = (CGFloat)i / 40.0;
        CGFloat mt = 1.0 - t;
        CGFloat x = left + (right - left) * t;
        CGFloat cy = mt * mt * y + 2 * mt * t * (y + sag * 2.0) + t * t * y;
        [points addObject:[NSValue valueWithCGPoint:CGPointMake(x, cy)]];
    }
    return @[points];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    [self removeBulbLayers];
    self.wireLayer.path = nil;

    UILabel *label = self.titleLabel;
    if (!label) return;

    NSArray<NSArray<NSValue *> *> *contours = [self contoursForLabel:label];
    BOOL fallback = NO;
    if (contours.count == 0) {
        contours = [self fallbackContours];
        fallback = YES;
    }
    if (contours.count == 0) return;

    CGMutablePathRef wire = CGPathCreateMutable();
    for (NSArray<NSValue *> *contour in contours) {
        if (contour.count < 2) continue;
        CGPoint first = contour.firstObject.CGPointValue;
        CGPathMoveToPoint(wire, NULL, first.x, first.y);
        for (NSUInteger i = 1; i < contour.count; i++) {
            CGPoint p = contour[i].CGPointValue;
            CGPathAddLineToPoint(wire, NULL, p.x, p.y);
        }
        CGPathCloseSubpath(wire);
    }
    self.wireLayer.frame = self.bounds;
    self.wireLayer.path = wire;
    CGPathRelease(wire);

    [CATransaction begin];
    [CATransaction setDisableActions:YES];
    [self layoutBulbsAlongContours:contours hangOutward:!fallback];
    [CATransaction commit];
}

- (void)layoutBulbsAlongContours:(NSArray<NSArray<NSValue *> *> *)contours hangOutward:(BOOL)hangOutward {
    CGFloat scale = self.traitCollection.displayScale;
    if (scale <= 0) scale = [UIScreen mainScreen].scale;

    __block NSInteger bulbIndex = 0;
    for (NSArray<NSValue *> *contour in contours) {
        RCEnumerateAlongContour(contour, 24.0, hangOutward, ^(CGPoint point, CGPoint baseDirection) {
            [self addBulbAtPoint:point baseDirection:baseDirection index:bulbIndex++ scale:scale];
        });
    }
}

- (void)addBulbAtPoint:(CGPoint)point baseDirection:(CGPoint)baseDirection
                 index:(NSInteger)index scale:(CGFloat)scale {
    UIImage *image = RCBulbImage(RCBulbColorForIndex(index), scale);
    CALayer *bulb = [CALayer layer];
    bulb.contents = (__bridge id)image.CGImage;
    bulb.contentsScale = image.scale;
    bulb.bounds = CGRectMake(0, 0, RCBulbImageSide, RCBulbImageSide);
    bulb.anchorPoint = CGPointMake(0.5, RCBulbBaseCenterY / RCBulbImageSide);
    bulb.position = point;
    bulb.opacity = self.reduceMotion ? 0.95 : 0.9;

    // The base stays on the wire and the glass turns to point away from it
    if (baseDirection.x != 0 || baseDirection.y != 0) {
        CGAffineTransform rotation = CGAffineTransformMakeRotation(atan2(baseDirection.x, -baseDirection.y));
        bulb.transform = CATransform3DMakeAffineTransform(rotation);
    }

    [self.layer addSublayer:bulb];
    [self.bulbLayers addObject:bulb];

    // Out-of-step twinkles: each bulb gets its own length and starting phase, worked out from
    // its place in the strand so neighbours never pulse together.
    if (!self.reduceMotion) {
        CFTimeInterval duration = 2.4 + ((index * 37) % 100) / 100.0 * 1.4;
        CFTimeInterval phase = ((index * 53) % 100) / 100.0 * duration;
        CABasicAnimation *twinkle = [CABasicAnimation animationWithKeyPath:@"opacity"];
        twinkle.fromValue = @0.70;
        twinkle.toValue = @1.0;
        twinkle.duration = duration;
        twinkle.autoreverses = YES;
        twinkle.repeatCount = HUGE_VALF;
        twinkle.timeOffset = phase;
        twinkle.timingFunction = [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut];
        [bulb addAnimation:twinkle forKey:@"twinkle"];
    }
}

- (void)removeBulbLayers {
    for (CALayer *layer in self.bulbLayers) {
        [layer removeAllAnimations];
        [layer removeFromSuperlayer];
    }
    [self.bulbLayers removeAllObjects];
}

@end
