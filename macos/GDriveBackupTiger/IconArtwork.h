// App icon artwork, drawn in code. Shared by IconGenerator.m (bundle icon)
// and AppearanceSupport.m (Dock icon for the Tiger look, snapshots).
// Each function draws into a 128 x 128 point square of the current
// graphics context, origin bottom left; scale the context for other sizes.
// Paths are written top-down like the design reference, so every function
// flips the context first.

#import <Cocoa/Cocoa.h>

static inline NSColor *GDTIconRGB(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [NSColor colorWithSRGBRed:r / 255.0 green:g / 255.0 blue:b / 255.0 alpha:a];
}

// NSShadow offsets and blur are in device units; scale them with the
// context so every icon size gets the same soft shadow. dy < 0 is down.
static inline void GDTIconSetShadow(NSColor *color, CGFloat dy, CGFloat blur) {
    CGAffineTransform ctm = CGContextGetCTM(NSGraphicsContext.currentContext.CGContext);
    CGFloat scale = sqrt(fabs(ctm.a * ctm.d - ctm.b * ctm.c));
    NSShadow *shadow = [[NSShadow alloc] init];
    shadow.shadowColor = color;
    shadow.shadowOffset = NSMakeSize(0, dy * scale);
    shadow.shadowBlurRadius = blur * scale;
    [shadow set];
}

static inline void GDTIconBeginTopDown(void) {
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *flip = [NSAffineTransform transform];
    [flip translateXBy:0 yBy:128];
    [flip scaleXBy:1 yBy:-1];
    [flip concat];
}

static inline void GDTIconFillLinear(NSBezierPath *path, NSGradient *gradient,
                                     NSPoint from, NSPoint to) {
    [NSGraphicsContext saveGraphicsState];
    [path addClip];
    [gradient drawFromPoint:from toPoint:to
                    options:NSGradientDrawsBeforeStartingLocation | NSGradientDrawsAfterEndingLocation];
    [NSGraphicsContext restoreGraphicsState];
}

static inline void GDTIconFillRadial(NSBezierPath *path, NSGradient *gradient,
                                     NSPoint center, CGFloat radius) {
    [NSGraphicsContext saveGraphicsState];
    [path addClip];
    [gradient drawFromCenter:center radius:0 toCenter:center radius:radius
                     options:NSGradientDrawsAfterEndingLocation];
    [NSGraphicsContext restoreGraphicsState];
}

static inline NSBezierPath *GDTIconPolygon(const NSPoint *points, NSUInteger count) {
    NSBezierPath *path = [NSBezierPath bezierPath];
    [path moveToPoint:points[0]];
    for (NSUInteger index = 1; index < count; index++) [path lineToPoint:points[index]];
    [path closePath];
    return path;
}

#pragma mark - Modern

/// Current macOS format: blue squircle on Apple's icon grid with a glass
/// edge, a glass drive with a green light and a white cloud with an arrow.
static inline void GDTIconDrawModern(void) {
    GDTIconBeginTopDown();
    // Apple's grid: the shape covers 824 of 1024 points.
    NSRect plate = NSMakeRect(12.5, 11.0, 103.0, 103.0);
    NSBezierPath *squircle = [NSBezierPath bezierPathWithRoundedRect:plate xRadius:23.0 yRadius:23.0];

    [NSGraphicsContext saveGraphicsState];
    GDTIconSetShadow([NSColor colorWithWhite:0 alpha:0.30], -1.5, 3.0);
    [GDTIconRGB(27, 95, 224, 1) setFill];
    [squircle fill];
    [NSGraphicsContext restoreGraphicsState];

    NSGradient *base = [[NSGradient alloc] initWithColorsAndLocations:
        GDTIconRGB(104, 190, 255, 1), 0.0,
        GDTIconRGB(58, 146, 252, 1), 0.45,
        GDTIconRGB(27, 95, 224, 1), 1.0, nil];
    GDTIconFillLinear(squircle, base, NSMakePoint(64, NSMinY(plate)), NSMakePoint(64, NSMaxY(plate)));

    // Soft light from the top left, like the layered icons of current macOS.
    NSGradient *sheen = [[NSGradient alloc] initWithColorsAndLocations:
        [NSColor colorWithWhite:1 alpha:0.30], 0.0,
        [NSColor colorWithWhite:1 alpha:0.0], 1.0, nil];
    GDTIconFillRadial(squircle, sheen, NSMakePoint(40, 20), 80);

    // Glass edge.
    NSBezierPath *edge = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(plate, 0.6, 0.6)
                                                        xRadius:22.4 yRadius:22.4];
    edge.lineWidth = 1.2;
    NSGradient *edgeGradient = [[NSGradient alloc] initWithColorsAndLocations:
        [NSColor colorWithWhite:1 alpha:0.75], 0.0,
        [NSColor colorWithWhite:1 alpha:0.15], 0.5,
        [NSColor colorWithWhite:1 alpha:0.35], 1.0, nil];
    [NSGraphicsContext saveGraphicsState];
    NSBezierPath *ring = [NSBezierPath bezierPath];
    [ring appendBezierPath:[NSBezierPath bezierPathWithRoundedRect:plate xRadius:23 yRadius:23]];
    [ring appendBezierPath:[[NSBezierPath bezierPathWithRoundedRect:NSInsetRect(plate, 1.3, 1.3)
                                                           xRadius:21.7 yRadius:21.7] bezierPathByReversingPath]];
    [ring addClip];
    [edgeGradient drawFromPoint:NSMakePoint(64, NSMinY(plate)) toPoint:NSMakePoint(64, NSMaxY(plate)) options:0];
    [NSGraphicsContext restoreGraphicsState];

    // Glass drive.
    NSRect driveRect = NSMakeRect(31, 62, 66, 34);
    NSBezierPath *drive = [NSBezierPath bezierPathWithRoundedRect:driveRect xRadius:10 yRadius:10];
    [NSGraphicsContext saveGraphicsState];
    GDTIconSetShadow([NSColor colorWithSRGBRed:0.02 green:0.18 blue:0.55 alpha:0.45], -2, 4);
    [[NSColor colorWithWhite:1 alpha:0.85] setFill];
    [drive fill];
    [NSGraphicsContext restoreGraphicsState];
    NSGradient *glass = [[NSGradient alloc] initWithColorsAndLocations:
        [NSColor colorWithWhite:1 alpha:0.98], 0.0,
        [NSColor colorWithSRGBRed:0.90 green:0.95 blue:1.0 alpha:0.90], 1.0, nil];
    GDTIconFillLinear(drive, glass, NSMakePoint(64, NSMinY(driveRect)), NSMakePoint(64, NSMaxY(driveRect)));
    [[NSColor colorWithWhite:1 alpha:0.9] setStroke];
    drive.lineWidth = 0.8;
    [drive stroke];

    NSBezierPath *slot = [NSBezierPath bezierPathWithRoundedRect:NSMakeRect(40, 76, 30, 6) xRadius:3 yRadius:3];
    [GDTIconRGB(27, 95, 224, 0.55) setFill];
    [slot fill];
    NSBezierPath *light = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(80, 75, 8, 8)];
    [GDTIconRGB(52, 199, 89, 1) setFill];
    [light fill];
    [[NSColor colorWithWhite:1 alpha:0.6] setFill];
    [[NSBezierPath bezierPathWithOvalInRect:NSMakeRect(82, 76, 3, 2.4)] fill];

    // Cloud with a download arrow, above the drive.
    NSBezierPath *cloud = [NSBezierPath bezierPath];
    [cloud moveToPoint:NSMakePoint(46, 56)];
    [cloud curveToPoint:NSMakePoint(42, 41) controlPoint1:NSMakePoint(37, 56) controlPoint2:NSMakePoint(34, 45)];
    [cloud curveToPoint:NSMakePoint(62, 33) controlPoint1:NSMakePoint(42, 30) controlPoint2:NSMakePoint(56, 25)];
    [cloud curveToPoint:NSMakePoint(82, 37) controlPoint1:NSMakePoint(67, 25) controlPoint2:NSMakePoint(81, 27)];
    [cloud curveToPoint:NSMakePoint(85, 54) controlPoint1:NSMakePoint(91, 37) controlPoint2:NSMakePoint(94, 49)];
    [cloud curveToPoint:NSMakePoint(81, 56) controlPoint1:NSMakePoint(84, 55) controlPoint2:NSMakePoint(83, 56)];
    [cloud closePath];
    [NSGraphicsContext saveGraphicsState];
    GDTIconSetShadow([NSColor colorWithSRGBRed:0.02 green:0.18 blue:0.55 alpha:0.35], -1, 3);
    [[NSColor colorWithWhite:1 alpha:0.97] setFill];
    [cloud fill];
    [NSGraphicsContext restoreGraphicsState];

    NSBezierPath *arrow = [NSBezierPath bezierPath];
    [arrow moveToPoint:NSMakePoint(64, 34)];
    [arrow lineToPoint:NSMakePoint(64, 51)];
    [arrow moveToPoint:NSMakePoint(57.5, 44.5)];
    [arrow lineToPoint:NSMakePoint(64, 51)];
    [arrow lineToPoint:NSMakePoint(70.5, 44.5)];
    arrow.lineWidth = 4.6;
    arrow.lineCapStyle = NSLineCapStyleRound;
    arrow.lineJoinStyle = NSLineJoinStyleRound;
    [GDTIconRGB(27, 95, 224, 1) setStroke];
    [arrow stroke];
    [NSGraphicsContext restoreGraphicsState];
}

#pragma mark - Tiger

/// Mac OS X 10.4 style: a free-standing aluminium drive in perspective with
/// a glossy blue cloud and a green arrow, casting a soft shadow.
static inline void GDTIconDrawTigerDrive(void) {
    GDTIconBeginTopDown();

    // Floor shadow.
    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *squash = [NSAffineTransform transform];
    [squash translateXBy:64 yBy:110];
    [squash scaleXBy:1 yBy:0.17];
    [squash concat];
    NSGradient *floor = [[NSGradient alloc] initWithColorsAndLocations:
        [NSColor colorWithWhite:0 alpha:0.42], 0.0,
        [NSColor colorWithWhite:0 alpha:0.20], 0.55,
        [NSColor colorWithWhite:0 alpha:0.0], 1.0, nil];
    [floor drawFromCenter:NSZeroPoint radius:0 toCenter:NSZeroPoint radius:54 options:0];
    [NSGraphicsContext restoreGraphicsState];

    // Left and right faces of the case.
    const NSPoint leftFace[] = {{16, 70}, {64, 92}, {64, 108}, {16, 86}};
    const NSPoint rightFace[] = {{64, 92}, {112, 70}, {112, 86}, {64, 108}};
    NSBezierPath *left = GDTIconPolygon(leftFace, 4);
    NSBezierPath *right = GDTIconPolygon(rightFace, 4);
    GDTIconFillLinear(left, [[NSGradient alloc] initWithColorsAndLocations:
        GDTIconRGB(196, 201, 207, 1), 0.0, GDTIconRGB(150, 157, 166, 1), 0.55,
        GDTIconRGB(118, 125, 134, 1), 1.0, nil], NSMakePoint(16, 78), NSMakePoint(64, 108));
    GDTIconFillLinear(right, [[NSGradient alloc] initWithColorsAndLocations:
        GDTIconRGB(170, 176, 184, 1), 0.0, GDTIconRGB(214, 218, 223, 1), 0.7,
        GDTIconRGB(188, 193, 199, 1), 1.0, nil], NSMakePoint(64, 100), NSMakePoint(112, 78));
    // Front vents on the left face.
    for (NSUInteger index = 0; index < 4; index++) {
        CGFloat offset = index * 3.2;
        NSBezierPath *vent = [NSBezierPath bezierPath];
        [vent moveToPoint:NSMakePoint(24, 80 + offset)];
        [vent lineToPoint:NSMakePoint(52, 93 + offset)];
        vent.lineWidth = 1.1;
        [GDTIconRGB(80, 86, 94, 0.45) setStroke];
        [vent stroke];
    }
    // Lower edge highlight and corner line.
    NSBezierPath *corner = [NSBezierPath bezierPath];
    [corner moveToPoint:NSMakePoint(64, 92)];
    [corner lineToPoint:NSMakePoint(64, 108)];
    corner.lineWidth = 1;
    [GDTIconRGB(108, 115, 124, 1) setStroke];
    [corner stroke];
    NSBezierPath *outline = [NSBezierPath bezierPath];
    [outline moveToPoint:NSMakePoint(16, 70)];
    [outline lineToPoint:NSMakePoint(16, 86)];
    [outline lineToPoint:NSMakePoint(64, 108)];
    [outline lineToPoint:NSMakePoint(112, 86)];
    [outline lineToPoint:NSMakePoint(112, 70)];
    outline.lineWidth = 1;
    [GDTIconRGB(96, 103, 112, 1) setStroke];
    [outline stroke];

    // Status light.
    NSBezierPath *led = [NSBezierPath bezierPathWithOvalInRect:NSMakeRect(97, 79, 5.4, 5.4)];
    [NSGraphicsContext saveGraphicsState];
    GDTIconSetShadow(GDTIconRGB(125, 255, 82, 0.9), 0, 3);
    [GDTIconRGB(125, 255, 82, 1) setFill];
    [led fill];
    [NSGraphicsContext restoreGraphicsState];
    [GDTIconRGB(45, 122, 18, 1) setStroke];
    led.lineWidth = 0.8;
    [led stroke];

    // Brushed aluminium top.
    const NSPoint topFace[] = {{16, 70}, {64, 48}, {112, 70}, {64, 92}};
    NSBezierPath *top = GDTIconPolygon(topFace, 4);
    GDTIconFillLinear(top, [[NSGradient alloc] initWithColorsAndLocations:
        GDTIconRGB(252, 252, 252, 1), 0.0, GDTIconRGB(226, 229, 233, 1), 0.45,
        GDTIconRGB(196, 201, 207, 1), 0.75, GDTIconRGB(160, 167, 176, 1), 1.0, nil],
        NSMakePoint(64, 48), NSMakePoint(64, 92));
    [NSGraphicsContext saveGraphicsState];
    [top addClip];
    for (CGFloat y = 50; y < 92; y += 2.0) {
        [[NSColor colorWithWhite:1 alpha:((NSInteger)y % 4 == 0) ? 0.18 : 0.0] setFill];
        NSRectFillUsingOperation(NSMakeRect(10, y, 108, 1), NSCompositingOperationSourceOver);
    }
    [NSGraphicsContext restoreGraphicsState];
    top.lineWidth = 1;
    [GDTIconRGB(123, 130, 139, 1) setStroke];
    [top stroke];
    NSBezierPath *rim = [NSBezierPath bezierPath];
    [rim moveToPoint:NSMakePoint(17.5, 70)];
    [rim lineToPoint:NSMakePoint(64, 49.2)];
    [rim lineToPoint:NSMakePoint(110.5, 70)];
    rim.lineWidth = 1.4;
    [[NSColor colorWithWhite:1 alpha:0.85] setStroke];
    [rim stroke];

    // Glossy blue cloud.
    NSBezierPath *cloud = [NSBezierPath bezierPath];
    [cloud moveToPoint:NSMakePoint(38, 52)];
    [cloud curveToPoint:NSMakePoint(33, 35) controlPoint1:NSMakePoint(28, 52) controlPoint2:NSMakePoint(24, 40)];
    [cloud curveToPoint:NSMakePoint(55, 26) controlPoint1:NSMakePoint(32, 23) controlPoint2:NSMakePoint(48, 17)];
    [cloud curveToPoint:NSMakePoint(79, 30) controlPoint1:NSMakePoint(60, 16) controlPoint2:NSMakePoint(77, 17)];
    [cloud curveToPoint:NSMakePoint(85, 48) controlPoint1:NSMakePoint(90, 29) controlPoint2:NSMakePoint(94, 43)];
    [cloud curveToPoint:NSMakePoint(77, 54) controlPoint1:NSMakePoint(85, 52) controlPoint2:NSMakePoint(81, 54)];
    [cloud closePath];
    [NSGraphicsContext saveGraphicsState];
    GDTIconSetShadow([NSColor colorWithWhite:0 alpha:0.35], -2, 3);
    [GDTIconRGB(31, 108, 203, 1) setFill];
    [cloud fill];
    [NSGraphicsContext restoreGraphicsState];
    GDTIconFillRadial(cloud, [[NSGradient alloc] initWithColorsAndLocations:
        GDTIconRGB(233, 246, 255, 1), 0.0, GDTIconRGB(95, 177, 245, 1), 0.55,
        GDTIconRGB(31, 108, 203, 1), 1.0, nil], NSMakePoint(50, 27), 40);
    cloud.lineWidth = 1.4;
    [GDTIconRGB(22, 80, 156, 1) setStroke];
    [cloud stroke];
    NSBezierPath *shine = [NSBezierPath bezierPath];
    [shine moveToPoint:NSMakePoint(36, 37)];
    [shine curveToPoint:NSMakePoint(56, 32) controlPoint1:NSMakePoint(40, 29) controlPoint2:NSMakePoint(50, 27)];
    [shine curveToPoint:NSMakePoint(77, 34) controlPoint1:NSMakePoint(62, 24) controlPoint2:NSMakePoint(74, 26)];
    shine.lineWidth = 2.4;
    shine.lineCapStyle = NSLineCapStyleRound;
    [[NSColor colorWithWhite:1 alpha:0.75] setStroke];
    [shine stroke];

    // Green download arrow.
    const NSPoint arrowPoints[] = {{58, 40}, {70, 40}, {70, 54}, {78, 54}, {64, 68}, {50, 54}, {58, 54}};
    NSBezierPath *arrow = GDTIconPolygon(arrowPoints, 7);
    arrow.lineJoinStyle = NSLineJoinStyleRound;
    [NSGraphicsContext saveGraphicsState];
    GDTIconSetShadow([NSColor colorWithWhite:0 alpha:0.35], -1.5, 2);
    [GDTIconRGB(31, 107, 11, 1) setFill];
    [arrow fill];
    [NSGraphicsContext restoreGraphicsState];
    GDTIconFillRadial(arrow, [[NSGradient alloc] initWithColorsAndLocations:
        GDTIconRGB(227, 255, 207, 1), 0.0, GDTIconRGB(72, 181, 36, 1), 0.6,
        GDTIconRGB(31, 107, 11, 1), 1.0, nil], NSMakePoint(61, 46), 26);
    arrow.lineWidth = 1.4;
    [GDTIconRGB(27, 94, 9, 1) setStroke];
    [arrow stroke];
    NSBezierPath *arrowShine = [NSBezierPath bezierPath];
    [arrowShine moveToPoint:NSMakePoint(60, 42.5)];
    [arrowShine lineToPoint:NSMakePoint(68, 42.5)];
    [arrowShine lineToPoint:NSMakePoint(68, 49)];
    arrowShine.lineWidth = 1.6;
    [[NSColor colorWithWhite:1 alpha:0.7] setStroke];
    [arrowShine stroke];

    [NSGraphicsContext restoreGraphicsState];
}

/// The Tiger drive on a light plate. Current macOS frames free-standing
/// icons in gray; a light square of the standard size keeps it clean.
static inline void GDTIconDrawTigerPlate(void) {
    GDTIconBeginTopDown();
    NSRect plate = NSMakeRect(12.5, 11.0, 103.0, 103.0);
    NSBezierPath *squircle = [NSBezierPath bezierPathWithRoundedRect:plate xRadius:23.0 yRadius:23.0];
    [NSGraphicsContext saveGraphicsState];
    GDTIconSetShadow([NSColor colorWithWhite:0 alpha:0.28], -1.5, 3.0);
    [[NSColor whiteColor] setFill];
    [squircle fill];
    [NSGraphicsContext restoreGraphicsState];
    GDTIconFillLinear(squircle, [[NSGradient alloc] initWithColorsAndLocations:
        GDTIconRGB(255, 255, 255, 1), 0.0, GDTIconRGB(236, 241, 248, 1), 0.6,
        GDTIconRGB(214, 223, 236, 1), 1.0, nil],
        NSMakePoint(64, NSMinY(plate)), NSMakePoint(64, NSMaxY(plate)));
    [NSGraphicsContext saveGraphicsState];
    [squircle addClip];
    // Faint pinstripes, a nod to the 2005 window ground.
    for (CGFloat y = NSMinY(plate); y < NSMaxY(plate); y += 4) {
        [[NSColor colorWithWhite:1 alpha:0.55] setFill];
        NSRectFillUsingOperation(NSMakeRect(NSMinX(plate), y, NSWidth(plate), 2), NSCompositingOperationSourceOver);
    }
    [NSGraphicsContext restoreGraphicsState];
    squircle.lineWidth = 0.8;
    [[NSColor colorWithWhite:0 alpha:0.12] setStroke];
    [squircle stroke];
    [NSGraphicsContext restoreGraphicsState];

    [NSGraphicsContext saveGraphicsState];
    NSAffineTransform *fit = [NSAffineTransform transform];
    [fit translateXBy:64 - 0.80 * 64 yBy:62.5 - 0.80 * 64];
    [fit scaleBy:0.80];
    [fit concat];
    GDTIconDrawTigerDrive();
    [NSGraphicsContext restoreGraphicsState];
}
