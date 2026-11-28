#import "AppearanceSupport.h"

#import "IconArtwork.h"

NSString *const GDTAppearanceDefaultsKey = @"GDTAppearance";
NSNotificationName const GDTAppearanceDidChangeNotification = @"GDTAppearanceDidChangeNotification";

static BOOL GDTAppearanceHasOverride = NO;
static GDTAppearanceStyle GDTAppearanceOverride = GDTAppearanceStyleModern;

GDTAppearanceStyle GDTAppearanceStyleFromIdentifier(NSString *identifier) {
    return [identifier isKindOfClass:NSString.class] &&
        [identifier.lowercaseString isEqualToString:@"tiger"]
        ? GDTAppearanceStyleTiger : GDTAppearanceStyleModern;
}

NSString *GDTAppearanceIdentifier(GDTAppearanceStyle style) {
    return style == GDTAppearanceStyleTiger ? @"tiger" : @"modern";
}

GDTAppearanceStyle GDTCurrentAppearance(void) {
    if (GDTAppearanceHasOverride) return GDTAppearanceOverride;
    return GDTAppearanceStyleFromIdentifier(
        [NSUserDefaults.standardUserDefaults stringForKey:GDTAppearanceDefaultsKey]);
}

BOOL GDTIsTigerAppearance(void) {
    return GDTCurrentAppearance() == GDTAppearanceStyleTiger;
}

void GDTOverrideAppearanceForProcess(GDTAppearanceStyle style) {
    GDTAppearanceHasOverride = YES;
    GDTAppearanceOverride = style;
}

void GDTSetAppearance(GDTAppearanceStyle style) {
    if (GDTAppearanceHasOverride) {
        GDTAppearanceOverride = style;
    } else {
        [NSUserDefaults.standardUserDefaults setObject:GDTAppearanceIdentifier(style)
                                                forKey:GDTAppearanceDefaultsKey];
    }
    [NSNotificationCenter.defaultCenter postNotificationName:GDTAppearanceDidChangeNotification
                                                      object:nil];
}

#pragma mark - Type

NSFont *GDTFont(CGFloat size, NSFontWeight weight) {
    if (GDTIsTigerAppearance()) {
        NSFont *lucida = [NSFont fontWithName:weight >= NSFontWeightSemibold
                              ? @"LucidaGrande-Bold" : @"LucidaGrande"
                                         size:size];
        if (lucida) return lucida;
    }
    return [NSFont systemFontOfSize:size weight:weight];
}

static NSFontWeight GDTFontWeightOf(NSFont *font) {
    NSDictionary *traits = [font.fontDescriptor objectForKey:NSFontTraitsAttribute];
    NSNumber *weight = [traits[NSFontWeightTrait] isKindOfClass:NSNumber.class]
        ? traits[NSFontWeightTrait] : nil;
    if (weight) return weight.doubleValue;
    return (font.fontDescriptor.symbolicTraits & NSFontDescriptorTraitBold)
        ? NSFontWeightBold : NSFontWeightRegular;
}

NSFont *GDTFontMatchingAppearance(NSFont *font) {
    if (!font) return GDTFont(NSFont.systemFontSize, NSFontWeightRegular);
    NSString *family = font.familyName ?: @"";
    BOOL lucida = [family isEqualToString:@"Lucida Grande"];
    BOOL system = [family isEqualToString:[NSFont systemFontOfSize:12].familyName];
    BOOL tiger = GDTIsTigerAppearance();
    if ((tiger && !system) || (!tiger && !lucida)) return font;
    NSFontWeight weight = GDTFontWeightOf(font);
    if (lucida) {
        weight = (font.fontDescriptor.symbolicTraits & NSFontDescriptorTraitBold)
            ? NSFontWeightSemibold : NSFontWeightRegular;
    }
    return GDTFont(font.pointSize, weight);
}

#pragma mark - Color

static NSColor *GDTSRGB(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [NSColor colorWithSRGBRed:r / 255.0 green:g / 255.0 blue:b / 255.0 alpha:a];
}

static BOOL GDTAppearanceIsDark(NSAppearance *appearance) {
    NSAppearanceName match = [appearance ?: NSAppearance.currentDrawingAppearance
        bestMatchFromAppearancesWithNames:@[NSAppearanceNameAqua, NSAppearanceNameDarkAqua]];
    return [match isEqualToString:NSAppearanceNameDarkAqua];
}

static NSColor *GDTResolved(NSColor *color, NSAppearance *appearance) {
    __block NSColor *resolved = color;
    [appearance performAsCurrentDrawingAppearance:^{
        resolved = [color colorUsingColorSpace:NSColorSpace.sRGBColorSpace] ?: color;
    }];
    return resolved;
}

static NSColor *GDTStatusColor(NSString *name, NSColor *tiger, NSColor *modern) {
    return [NSColor colorWithName:name dynamicProvider:^NSColor *(NSAppearance *appearance) {
        return GDTIsTigerAppearance() ? tiger : GDTResolved(modern, appearance);
    }];
}

NSColor *GDTSuccessColor(void) {
    static NSColor *color;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        color = GDTStatusColor(@"GDTSuccess", GDTSRGB(26, 122, 46, 1), NSColor.systemGreenColor);
    });
    return color;
}

NSColor *GDTFailureColor(void) {
    static NSColor *color;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        color = GDTStatusColor(@"GDTFailure", GDTSRGB(178, 26, 20, 1), NSColor.systemRedColor);
    });
    return color;
}

NSColor *GDTWarningColor(void) {
    static NSColor *color;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        color = GDTStatusColor(@"GDTWarning", GDTSRGB(180, 100, 6, 1), NSColor.systemOrangeColor);
    });
    return color;
}

NSColor *GDTActiveColor(void) {
    static NSColor *color;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        color = GDTStatusColor(@"GDTActive", GDTSRGB(16, 82, 184, 1), NSColor.controlAccentColor);
    });
    return color;
}

NSColor *GDTNeutralColor(void) {
    static NSColor *color;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        color = GDTStatusColor(@"GDTNeutral", GDTSRGB(107, 107, 107, 1), NSColor.secondaryLabelColor);
    });
    return color;
}

#pragma mark - Drawing helpers

static BOOL GDTContextIsFlipped(void) {
    return NSGraphicsContext.currentContext.isFlipped;
}

/// Fills path with a gradient running from the visual top to the bottom of
/// rect, in flipped and unflipped views alike.
static void GDTFillTopToBottom(NSBezierPath *path, NSGradient *gradient, NSRect rect) {
    BOOL flipped = GDTContextIsFlipped();
    NSPoint top = NSMakePoint(NSMidX(rect), flipped ? NSMinY(rect) : NSMaxY(rect));
    NSPoint bottom = NSMakePoint(NSMidX(rect), flipped ? NSMaxY(rect) : NSMinY(rect));
    [NSGraphicsContext saveGraphicsState];
    [path addClip];
    [gradient drawFromPoint:top toPoint:bottom
                    options:NSGradientDrawsBeforeStartingLocation | NSGradientDrawsAfterEndingLocation];
    [NSGraphicsContext restoreGraphicsState];
}

/// The part of rect at the visual top with the given height.
static NSRect GDTTopSlice(NSRect rect, CGFloat height) {
    return GDTContextIsFlipped()
        ? NSMakeRect(NSMinX(rect), NSMinY(rect), NSWidth(rect), height)
        : NSMakeRect(NSMinX(rect), NSMaxY(rect) - height, NSWidth(rect), height);
}

/// Moves a rect visually down by delta.
static NSRect GDTOffsetDown(NSRect rect, CGFloat delta) {
    return NSOffsetRect(rect, 0, GDTContextIsFlipped() ? delta : -delta);
}

static void GDTDrawInnerShadow(NSBezierPath *path, NSRect rect, CGFloat depth, CGFloat alpha) {
    [NSGraphicsContext saveGraphicsState];
    [path addClip];
    NSGradient *shade = [[NSGradient alloc] initWithColorsAndLocations:
        [NSColor colorWithWhite:0 alpha:alpha], 0.0,
        [NSColor colorWithWhite:0 alpha:0.0], 1.0, nil];
    NSRect slice = GDTTopSlice(rect, depth);
    GDTFillTopToBottom([NSBezierPath bezierPathWithRect:slice], shade, slice);
    [NSGraphicsContext restoreGraphicsState];
}

#pragma mark - Surfaces

static NSColor *GDTPinstripeColor(void) {
    static NSColor *color;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        NSImage *stripe = [NSImage imageWithSize:NSMakeSize(8, 4) flipped:NO
                                  drawingHandler:^BOOL(NSRect rect) {
            [GDTSRGB(229, 229, 229, 1) setFill];
            NSRectFill(rect);
            [GDTSRGB(238, 238, 238, 1) setFill];
            NSRectFill(NSMakeRect(0, 2, NSWidth(rect), 2));
            return YES;
        }];
        color = [NSColor colorWithPatternImage:stripe];
    });
    return color;
}

void GDTDrawWindowBackground(NSRect rect) {
    if (GDTIsTigerAppearance()) {
        [GDTPinstripeColor() setFill];
    } else {
        [NSColor.windowBackgroundColor setFill];
    }
    NSRectFill(rect);
}

static void GDTDrawModernCard(NSRect rect, CGFloat radius) {
    BOOL dark = GDTAppearanceIsDark(nil);
    NSBezierPath *card = [NSBezierPath bezierPathWithRoundedRect:rect xRadius:radius yRadius:radius];
    [NSGraphicsContext saveGraphicsState];
    if (!dark) {
        NSShadow *shadow = [[NSShadow alloc] init];
        shadow.shadowColor = [NSColor colorWithWhite:0 alpha:0.10];
        shadow.shadowOffset = NSMakeSize(0, -1);
        shadow.shadowBlurRadius = 3;
        [shadow set];
    }
    [(dark ? [NSColor colorWithWhite:1 alpha:0.06] : NSColor.whiteColor) setFill];
    [card fill];
    [NSGraphicsContext restoreGraphicsState];
    NSBezierPath *edge = [NSBezierPath bezierPathWithRoundedRect:NSInsetRect(rect, 0.25, 0.25)
                                                        xRadius:radius yRadius:radius];
    edge.lineWidth = 0.5;
    [(dark ? [NSColor colorWithWhite:1 alpha:0.10] : [NSColor colorWithWhite:0 alpha:0.06]) setStroke];
    [edge stroke];
}

static void GDTDrawTigerBox(NSRect rect) {
    NSRect box = NSInsetRect(NSIntegralRect(rect), 0.5, 0.5);
    NSBezierPath *path = [NSBezierPath bezierPathWithRoundedRect:box xRadius:5 yRadius:5];
    // Light bevel under the box.
    NSBezierPath *bevel = [NSBezierPath bezierPathWithRoundedRect:GDTOffsetDown(box, 1) xRadius:5 yRadius:5];
    [[NSColor colorWithWhite:1 alpha:0.65] setStroke];
    [bevel stroke];
    [[NSColor colorWithWhite:1 alpha:0.50] setFill];
    [path fill];
    [[NSColor colorWithWhite:0 alpha:0.035] setFill];
    [path fill];
    GDTDrawInnerShadow(path, box, 4, 0.16);
    [GDTSRGB(169, 169, 169, 1) setStroke];
    path.lineWidth = 1;
    [path stroke];
}

void GDTDrawGroupBox(NSRect rect) {
    if (GDTIsTigerAppearance()) {
        GDTDrawTigerBox(rect);
    } else {
        GDTDrawModernCard(rect, 12);
    }
}

void GDTDrawGroupSeparator(NSRect groupRect, CGFloat y) {
    if (GDTIsTigerAppearance()) return;
    [NSColor.separatorColor setFill];
    NSRectFillUsingOperation(NSMakeRect(NSMinX(groupRect) + 16, round(y), NSWidth(groupRect) - 32, 1),
                             NSCompositingOperationSourceOver);
}

void GDTDrawList(NSRect rect, NSArray<NSNumber *> *rowEdges) {
    if (!GDTIsTigerAppearance()) {
        GDTDrawModernCard(rect, 12);
        for (NSUInteger index = 1; index + 1 < rowEdges.count; index++) {
            GDTDrawGroupSeparator(rect, rowEdges[index].doubleValue);
        }
        return;
    }
    NSRect list = NSIntegralRect(rect);
    [NSColor.whiteColor setFill];
    NSRectFill(list);
    for (NSUInteger index = 1; index + 1 < rowEdges.count; index += 2) {
        CGFloat top = rowEdges[index].doubleValue;
        CGFloat bottom = rowEdges[index + 1].doubleValue;
        [GDTSRGB(237, 243, 254, 1) setFill];
        NSRectFill(NSMakeRect(NSMinX(list), MIN(top, bottom), NSWidth(list), fabs(bottom - top)));
    }
    [GDTSRGB(142, 142, 142, 1) setStroke];
    NSBezierPath *border = [NSBezierPath bezierPathWithRect:NSInsetRect(list, 0.5, 0.5)];
    border.lineWidth = 1;
    [border stroke];
}

#pragma mark - Aqua gel

typedef NS_ENUM(NSInteger, GDTGelTone) {
    GDTGelToneWhite,
    GDTGelToneBlue,
    GDTGelTonePressed,
};

static void GDTDrawGel(NSBezierPath *shape, NSRect rect, GDTGelTone tone, CGFloat radius) {
    // Drop shadow and, for the default button, the soft blue glow.
    [NSGraphicsContext saveGraphicsState];
    NSShadow *shadow = [[NSShadow alloc] init];
    shadow.shadowColor = tone == GDTGelToneBlue
        ? GDTSRGB(70, 140, 235, 0.65) : [NSColor colorWithWhite:0 alpha:0.28];
    shadow.shadowOffset = NSMakeSize(0, tone == GDTGelToneBlue ? 0 : -1);
    shadow.shadowBlurRadius = tone == GDTGelToneBlue ? 4 : 1.2;
    [shadow set];
    [[NSColor colorWithWhite:0.5 alpha:1] setFill];
    [shape fill];
    [NSGraphicsContext restoreGraphicsState];

    NSGradient *body = nil;
    NSColor *border = nil;
    switch (tone) {
        case GDTGelToneBlue:
            body = [[NSGradient alloc] initWithColorsAndLocations:
                GDTSRGB(136, 186, 244, 1), 0.0, GDTSRGB(78, 149, 236, 1), 0.49,
                GDTSRGB(42, 120, 226, 1), 0.51, GDTSRGB(92, 168, 245, 1), 0.82,
                GDTSRGB(176, 222, 255, 1), 1.0, nil];
            border = GDTSRGB(36, 76, 158, 1);
            break;
        case GDTGelTonePressed:
            body = [[NSGradient alloc] initWithColorsAndLocations:
                GDTSRGB(104, 150, 214, 1), 0.0, GDTSRGB(58, 114, 200, 1), 0.49,
                GDTSRGB(26, 86, 186, 1), 0.51, GDTSRGB(64, 132, 214, 1), 0.82,
                GDTSRGB(140, 196, 246, 1), 1.0, nil];
            border = GDTSRGB(24, 56, 128, 1);
            break;
        case GDTGelToneWhite:
            body = [[NSGradient alloc] initWithColorsAndLocations:
                GDTSRGB(250, 250, 250, 1), 0.0, GDTSRGB(240, 240, 240, 1), 0.49,
                GDTSRGB(219, 219, 219, 1), 0.51, GDTSRGB(234, 234, 234, 1), 0.82,
                GDTSRGB(252, 252, 252, 1), 1.0, nil];
            border = GDTSRGB(125, 125, 125, 1);
            break;
    }
    GDTFillTopToBottom(shape, body, rect);

    // Specular cap over the upper half: the glass of Aqua.
    CGFloat inset = MIN(radius * 0.55, NSWidth(rect) * 0.2);
    NSRect cap = GDTTopSlice(NSInsetRect(rect, inset, 0), NSHeight(rect) * 0.48);
    cap = GDTOffsetDown(cap, 1);
    NSBezierPath *capPath = [NSBezierPath bezierPathWithRoundedRect:cap
                                                           xRadius:MIN(radius, NSHeight(cap) / 2)
                                                           yRadius:NSHeight(cap) / 2];
    NSGradient *gloss = [[NSGradient alloc] initWithColorsAndLocations:
        [NSColor colorWithWhite:1 alpha:tone == GDTGelToneWhite ? 0.95 : 0.85], 0.0,
        [NSColor colorWithWhite:1 alpha:tone == GDTGelToneWhite ? 0.35 : 0.18], 1.0, nil];
    GDTFillTopToBottom(capPath, gloss, cap);

    [border setStroke];
    shape.lineWidth = 1;
    [shape stroke];
}

static NSRect GDTPillRect(NSRect frame, NSControlSize size) {
    CGFloat height = size == NSControlSizeSmall || size == NSControlSizeMini ? 17 : 21;
    height = MIN(height, NSHeight(frame) - 2);
    NSRect pill = NSMakeRect(NSMinX(frame) + 3, round(NSMidY(frame) - height / 2),
                             NSWidth(frame) - 6, height);
    return NSInsetRect(pill, 0.5, 0.5);
}

@interface GDTAquaButtonCell : NSButtonCell
@end

@implementation GDTAquaButtonCell

- (BOOL)gdt_drawsAqua {
    return GDTIsTigerAppearance() && self.bezelStyle == NSBezelStylePush;
}

/// Modern main action: an accent-filled bezel with white text, also while
/// the window is inactive. Custom cells use AppKit's cell drawing, which
/// ignores bezelColor, so the fill is drawn here in the native geometry.
- (BOOL)gdt_drawsModernAccent {
    return !GDTIsTigerAppearance() && self.bezelStyle == NSBezelStylePush &&
        [self.keyEquivalent isEqualToString:@"\r"] && self.isEnabled &&
        self.controlSize == NSControlSizeRegular;
}

- (void)drawBezelWithFrame:(NSRect)frame inView:(NSView *)controlView {
    if ([self gdt_drawsModernAccent]) {
        CGFloat height = MIN(24, NSHeight(frame));
        NSRect bezel = NSMakeRect(NSMinX(frame), round(NSMidY(frame) - height / 2), NSWidth(frame), height);
        NSColor *accent = NSColor.controlAccentColor;
        if (self.isHighlighted) {
            accent = [accent blendedColorWithFraction:0.18 ofColor:NSColor.blackColor] ?: accent;
        }
        [accent setFill];
        [[NSBezierPath bezierPathWithRoundedRect:bezel xRadius:6 yRadius:6] fill];
        return;
    }
    if (![self gdt_drawsAqua]) {
        [super drawBezelWithFrame:frame inView:controlView];
        return;
    }
    NSRect pill = GDTPillRect(frame, self.controlSize);
    NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:pill
                                                         xRadius:NSHeight(pill) / 2
                                                         yRadius:NSHeight(pill) / 2];
    GDTGelTone tone = GDTGelToneWhite;
    if (self.isHighlighted) {
        tone = GDTGelTonePressed;
    } else if ([self.keyEquivalent isEqualToString:@"\r"] && self.isEnabled) {
        tone = GDTGelToneBlue;
    }
    [NSGraphicsContext saveGraphicsState];
    if (!self.isEnabled) {
        CGContextSetAlpha(NSGraphicsContext.currentContext.CGContext, 0.55);
    }
    GDTDrawGel(shape, pill, tone, NSHeight(pill) / 2);
    [NSGraphicsContext restoreGraphicsState];
}

- (NSRect)drawTitle:(NSAttributedString *)title withFrame:(NSRect)frame inView:(NSView *)controlView {
    if ([self gdt_drawsModernAccent]) {
        NSMutableAttributedString *white = [title mutableCopy];
        [white addAttribute:NSForegroundColorAttributeName value:NSColor.whiteColor
                      range:NSMakeRange(0, white.length)];
        return [super drawTitle:white withFrame:frame inView:controlView];
    }
    if (![self gdt_drawsAqua]) {
        return [super drawTitle:title withFrame:frame inView:controlView];
    }
    NSRect pill = GDTPillRect(controlView ? controlView.bounds : frame, self.controlSize);
    NSMutableParagraphStyle *paragraph = [[NSMutableParagraphStyle alloc] init];
    paragraph.alignment = NSTextAlignmentCenter;
    paragraph.lineBreakMode = NSLineBreakByTruncatingTail;
    NSDictionary *attributes = @{
        NSFontAttributeName: self.font ?: GDTFont(13, NSFontWeightRegular),
        NSForegroundColorAttributeName: self.isEnabled
            ? NSColor.blackColor : [NSColor colorWithWhite:0 alpha:0.4],
        NSParagraphStyleAttributeName: paragraph
    };
    NSString *text = title.string ?: @"";
    NSSize size = [text sizeWithAttributes:attributes];
    NSRect textRect = NSMakeRect(NSMinX(pill) + 8, round(NSMidY(pill) - size.height / 2),
                                 NSWidth(pill) - 16, ceil(size.height));
    [text drawInRect:textRect withAttributes:attributes];
    return textRect;
}

- (void)drawFocusRingMaskWithFrame:(NSRect)frame inView:(NSView *)controlView {
    if (![self gdt_drawsAqua]) {
        [super drawFocusRingMaskWithFrame:frame inView:controlView];
        return;
    }
    NSRect pill = GDTPillRect(frame, self.controlSize);
    [[NSBezierPath bezierPathWithRoundedRect:pill xRadius:NSHeight(pill) / 2
                                     yRadius:NSHeight(pill) / 2] fill];
}

- (NSRect)focusRingMaskBoundsForFrame:(NSRect)frame inView:(NSView *)controlView {
    return [self gdt_drawsAqua] ? GDTPillRect(frame, self.controlSize)
        : [super focusRingMaskBoundsForFrame:frame inView:controlView];
}

@end

@interface GDTAquaButton : NSButton
@end

@implementation GDTAquaButton
+ (Class)cellClass {
    return GDTAquaButtonCell.class;
}

@end

NSButton *GDTMakePushButton(NSRect frame) {
    NSButton *button = [[GDTAquaButton alloc] initWithFrame:frame];
    button.bezelStyle = NSBezelStylePush;
    [button setButtonType:NSButtonTypeMomentaryPushIn];
    button.font = GDTFont(13, NSFontWeightRegular);
    return button;
}

void GDTMakeDefaultButton(NSButton *button) {
    button.keyEquivalent = @"\r";
}

#pragma mark - Aqua check box and text field

@interface GDTAquaCheckboxCell : NSButtonCell
@end

@implementation GDTAquaCheckboxCell

- (void)drawImage:(NSImage *)image withFrame:(NSRect)frame inView:(NSView *)controlView {
    if (!GDTIsTigerAppearance()) {
        [super drawImage:image withFrame:frame inView:controlView];
        return;
    }
    CGFloat side = 14;
    NSRect box = NSInsetRect(NSMakeRect(round(NSMidX(frame) - side / 2), round(NSMidY(frame) - side / 2),
                                        side, side), 0.5, 0.5);
    NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:box xRadius:3 yRadius:3];
    BOOL on = self.state == NSControlStateValueOn;
    [NSGraphicsContext saveGraphicsState];
    if (!self.isEnabled) CGContextSetAlpha(NSGraphicsContext.currentContext.CGContext, 0.5);
    GDTDrawGel(shape, box, self.isHighlighted ? GDTGelTonePressed : (on ? GDTGelToneBlue : GDTGelToneWhite), 3);
    if (on) {
        BOOL flipped = GDTContextIsFlipped();
        CGFloat dy = flipped ? 1 : -1;
        NSBezierPath *check = [NSBezierPath bezierPath];
        [check moveToPoint:NSMakePoint(NSMinX(box) + 3, NSMidY(box))];
        [check lineToPoint:NSMakePoint(NSMinX(box) + 6, NSMidY(box) + dy * 3.5)];
        [check lineToPoint:NSMakePoint(NSMaxX(box) - 1.5, NSMidY(box) - dy * 6)];
        check.lineWidth = 2.2;
        check.lineCapStyle = NSLineCapStyleRound;
        check.lineJoinStyle = NSLineJoinStyleRound;
        [NSColor.blackColor setStroke];
        [check stroke];
    }
    [NSGraphicsContext restoreGraphicsState];
}

@end

@interface GDTAquaCheckbox : NSButton
@end

@implementation GDTAquaCheckbox
+ (Class)cellClass {
    return GDTAquaCheckboxCell.class;
}
@end

NSButton *GDTMakeCheckbox(NSRect frame) {
    NSButton *checkbox = [[GDTAquaCheckbox alloc] initWithFrame:frame];
    [checkbox setButtonType:NSButtonTypeSwitch];
    checkbox.font = GDTFont(13, NSFontWeightRegular);
    return checkbox;
}

@interface GDTAquaTextFieldCell : NSTextFieldCell
@end

@implementation GDTAquaTextFieldCell

// Tiger's square white field with a darker top edge and a soft inner shadow.
- (void)drawWithFrame:(NSRect)frame inView:(NSView *)controlView {
    if (!GDTIsTigerAppearance() || !self.isBezeled) {
        [super drawWithFrame:frame inView:controlView];
        return;
    }
    NSRect field = NSInsetRect(frame, 1, 1);
    [NSColor.whiteColor setFill];
    NSRectFill(field);
    GDTDrawInnerShadow([NSBezierPath bezierPathWithRect:field], field, 3, 0.12);
    [GDTSRGB(184, 184, 184, 1) setFill];
    NSFrameRect(field);
    [GDTSRGB(132, 132, 132, 1) setFill];
    NSRectFill(GDTTopSlice(field, 1));
    [self drawInteriorWithFrame:frame inView:controlView];
}

@end

@interface GDTAquaTextField : NSTextField
@end

@implementation GDTAquaTextField
+ (Class)cellClass {
    return GDTAquaTextFieldCell.class;
}
@end

NSTextField *GDTMakeTextField(NSRect frame) {
    NSTextField *field = [[GDTAquaTextField alloc] initWithFrame:frame];
    field.bezeled = YES;
    field.editable = YES;
    field.selectable = YES;
    field.drawsBackground = YES;
    field.bezelStyle = GDTIsTigerAppearance() ? NSTextFieldSquareBezel : NSTextFieldRoundedBezel;
    return field;
}

#pragma mark - Aqua pop-up

@interface GDTAquaPopUpButtonCell : NSPopUpButtonCell
@end

@implementation GDTAquaPopUpButtonCell

- (void)drawBezelWithFrame:(NSRect)frame inView:(NSView *)controlView {
    if (!GDTIsTigerAppearance() || !self.isBordered) {
        [super drawBezelWithFrame:frame inView:controlView];
        return;
    }
    CGFloat height = MIN(21, NSHeight(frame) - 2);
    NSRect box = NSInsetRect(NSMakeRect(NSMinX(frame) + 3, round(NSMidY(frame) - height / 2),
                                        NSWidth(frame) - 6, height), 0.5, 0.5);
    NSBezierPath *shape = [NSBezierPath bezierPathWithRoundedRect:box xRadius:5 yRadius:5];
    [NSGraphicsContext saveGraphicsState];
    if (!self.isEnabled) CGContextSetAlpha(NSGraphicsContext.currentContext.CGContext, 0.55);
    GDTDrawGel(shape, box, self.isHighlighted ? GDTGelTonePressed : GDTGelToneWhite, 5);

    // The blue arrow segment on the right.
    CGFloat segmentWidth = 20;
    NSRect segment = NSMakeRect(NSMaxX(box) - segmentWidth, NSMinY(box), segmentWidth, NSHeight(box));
    [NSGraphicsContext saveGraphicsState];
    [shape addClip];
    NSBezierPath *segmentPath = [NSBezierPath bezierPathWithRect:segment];
    NSGradient *blue = [[NSGradient alloc] initWithColorsAndLocations:
        GDTSRGB(207, 230, 255, 1), 0.0, GDTSRGB(127, 182, 240, 1), 0.47,
        GDTSRGB(59, 141, 230, 1), 0.52, GDTSRGB(140, 198, 248, 1), 1.0, nil];
    GDTFillTopToBottom(segmentPath, blue, segment);
    NSRect cap = GDTOffsetDown(GDTTopSlice(NSInsetRect(segment, 2, 0), NSHeight(segment) * 0.45), 1);
    GDTFillTopToBottom([NSBezierPath bezierPathWithRoundedRect:cap xRadius:3 yRadius:3],
        [[NSGradient alloc] initWithColorsAndLocations:
            [NSColor colorWithWhite:1 alpha:0.75], 0.0, [NSColor colorWithWhite:1 alpha:0.15], 1.0, nil], cap);
    [GDTSRGB(42, 79, 154, 1) setFill];
    NSRectFill(NSMakeRect(NSMinX(segment), NSMinY(segment), 1, NSHeight(segment)));
    [NSGraphicsContext restoreGraphicsState];
    [GDTSRGB(42, 79, 154, 1) setStroke];
    [shape stroke];

    // White up and down arrows.
    CGFloat midX = NSMidX(segment) + 0.5;
    CGFloat midY = NSMidY(segment);
    CGFloat direction = GDTContextIsFlipped() ? 1 : -1;
    NSBezierPath *arrows = [NSBezierPath bezierPath];
    [arrows moveToPoint:NSMakePoint(midX - 3.5, midY - direction * 1.5)];
    [arrows lineToPoint:NSMakePoint(midX + 3.5, midY - direction * 1.5)];
    [arrows lineToPoint:NSMakePoint(midX, midY - direction * 6)];
    [arrows closePath];
    [arrows moveToPoint:NSMakePoint(midX - 3.5, midY + direction * 1.5)];
    [arrows lineToPoint:NSMakePoint(midX + 3.5, midY + direction * 1.5)];
    [arrows lineToPoint:NSMakePoint(midX, midY + direction * 6)];
    [arrows closePath];
    NSShadow *emboss = [[NSShadow alloc] init];
    emboss.shadowColor = [NSColor colorWithWhite:0 alpha:0.45];
    emboss.shadowOffset = NSMakeSize(0, -0.5);
    emboss.shadowBlurRadius = 0.5;
    [emboss set];
    [NSColor.whiteColor setFill];
    [arrows fill];
    [NSGraphicsContext restoreGraphicsState];
}

- (NSRect)drawTitle:(NSAttributedString *)title withFrame:(NSRect)frame inView:(NSView *)controlView {
    if (!GDTIsTigerAppearance()) {
        return [super drawTitle:title withFrame:frame inView:controlView];
    }
    NSMutableAttributedString *black = [title mutableCopy];
    [black addAttribute:NSForegroundColorAttributeName
                  value:self.isEnabled ? NSColor.blackColor : [NSColor colorWithWhite:0 alpha:0.4]
                  range:NSMakeRange(0, black.length)];
    return [super drawTitle:black withFrame:frame inView:controlView];
}

@end

@interface GDTAquaPopUpButton : NSPopUpButton
@end

@implementation GDTAquaPopUpButton
+ (Class)cellClass {
    return GDTAquaPopUpButtonCell.class;
}
@end

NSPopUpButton *GDTMakePopUpButton(NSRect frame) {
    NSPopUpButton *popup = [[GDTAquaPopUpButton alloc] initWithFrame:frame pullsDown:NO];
    popup.font = GDTFont(13, NSFontWeightRegular);
    return popup;
}

#pragma mark - Aqua progress bar

@interface GDTAquaProgressIndicator : NSProgressIndicator
@property(nonatomic) CGFloat gdt_phase;
@property(nonatomic) BOOL gdt_animating;
@property(nonatomic, strong) NSTimer *gdt_timer;
@end

@implementation GDTAquaProgressIndicator

- (void)gdt_updateTimer {
    BOOL wanted = self.gdt_animating && self.indeterminate && GDTIsTigerAppearance() &&
        !NSWorkspace.sharedWorkspace.accessibilityDisplayShouldReduceMotion && !self.hidden;
    if (wanted && !self.gdt_timer) {
        __weak typeof(self) weakSelf = self;
        self.gdt_timer = [NSTimer timerWithTimeInterval:1.0 / 20.0 repeats:YES block:^(NSTimer *timer) {
            (void)timer;
            typeof(self) strongSelf = weakSelf;
            strongSelf.gdt_phase = fmod(strongSelf.gdt_phase + 1.0, 16.0);
            strongSelf.needsDisplay = YES;
        }];
        [NSRunLoop.mainRunLoop addTimer:self.gdt_timer forMode:NSRunLoopCommonModes];
    } else if (!wanted && self.gdt_timer) {
        [self.gdt_timer invalidate];
        self.gdt_timer = nil;
    }
}

- (void)startAnimation:(id)sender {
    self.gdt_animating = YES;
    [super startAnimation:sender];
    [self gdt_updateTimer];
}

- (void)stopAnimation:(id)sender {
    self.gdt_animating = NO;
    [super stopAnimation:sender];
    [self gdt_updateTimer];
}

- (void)setIndeterminate:(BOOL)indeterminate {
    [super setIndeterminate:indeterminate];
    [self gdt_updateTimer];
}

- (void)setHidden:(BOOL)hidden {
    [super setHidden:hidden];
    [self gdt_updateTimer];
}

- (void)gdt_applyAppearance {
    [self gdt_updateTimer];
    self.needsDisplay = YES;
}

- (void)dealloc {
    [_gdt_timer invalidate];
}

- (void)drawRect:(NSRect)dirtyRect {
    if (!GDTIsTigerAppearance()) {
        [super drawRect:dirtyRect];
        return;
    }
    CGFloat height = MIN(14, NSHeight(self.bounds) - 1);
    NSRect track = NSInsetRect(NSMakeRect(1, round(NSMidY(self.bounds) - height / 2),
                                          NSWidth(self.bounds) - 2, height), 0.5, 0.5);
    NSBezierPath *trackPath = [NSBezierPath bezierPathWithRoundedRect:track
                                                             xRadius:NSHeight(track) / 2
                                                             yRadius:NSHeight(track) / 2];
    GDTFillTopToBottom(trackPath, [[NSGradient alloc] initWithColorsAndLocations:
        GDTSRGB(214, 214, 214, 1), 0.0, GDTSRGB(250, 250, 250, 1), 1.0, nil], track);
    GDTDrawInnerShadow(trackPath, track, 3, 0.22);

    CGFloat fraction = 1.0;
    if (!self.indeterminate) {
        CGFloat span = MAX(self.maxValue - self.minValue, 0.0001);
        fraction = MAX(0.0, MIN(1.0, (self.doubleValue - self.minValue) / span));
    }
    if (fraction > 0) {
        NSRect fill = track;
        fill.size.width = MAX(NSHeight(track), NSWidth(track) * fraction);
        NSBezierPath *fillPath = [NSBezierPath bezierPathWithRoundedRect:fill
                                                                xRadius:NSHeight(fill) / 2
                                                                yRadius:NSHeight(fill) / 2];
        [NSGraphicsContext saveGraphicsState];
        [fillPath addClip];
        NSColor *dark = self.indeterminate ? GDTSRGB(70, 140, 225, 1) : GDTSRGB(47, 120, 216, 1);
        NSColor *light = self.indeterminate ? GDTSRGB(220, 236, 252, 1) : GDTSRGB(108, 176, 245, 1);
        [dark setFill];
        NSRectFill(fill);
        [light setFill];
        CGFloat h = NSHeight(fill);
        CGFloat phase = self.gdt_phase;
        for (CGFloat x = NSMinX(fill) - h - 16 + phase; x < NSMaxX(fill) + h; x += 16) {
            NSBezierPath *stripe = [NSBezierPath bezierPath];
            [stripe moveToPoint:NSMakePoint(x, NSMinY(fill))];
            [stripe lineToPoint:NSMakePoint(x + 8, NSMinY(fill))];
            [stripe lineToPoint:NSMakePoint(x + 8 + h, NSMaxY(fill))];
            [stripe lineToPoint:NSMakePoint(x + h, NSMaxY(fill))];
            [stripe closePath];
            [stripe fill];
        }
        GDTFillTopToBottom([NSBezierPath bezierPathWithRect:fill], [[NSGradient alloc]
            initWithColorsAndLocations:
                [NSColor colorWithWhite:1 alpha:0.70], 0.0,
                [NSColor colorWithWhite:1 alpha:0.25], 0.49,
                [NSColor colorWithWhite:1 alpha:0.0], 0.51,
                [NSColor colorWithWhite:0 alpha:0.06], 0.8,
                [NSColor colorWithWhite:1 alpha:0.25], 1.0, nil], fill);
        [NSGraphicsContext restoreGraphicsState];
        [GDTSRGB(40, 86, 170, 0.9) setStroke];
        fillPath.lineWidth = 1;
        [fillPath stroke];
    }
    [GDTSRGB(111, 111, 111, 1) setStroke];
    trackPath.lineWidth = 1;
    [trackPath stroke];
}

@end

NSProgressIndicator *GDTMakeProgressBar(NSRect frame) {
    NSProgressIndicator *bar = [[GDTAquaProgressIndicator alloc] initWithFrame:frame];
    bar.style = NSProgressIndicatorStyleBar;
    return bar;
}

#pragma mark - Aqua table

@interface GDTAquaTableView : NSTableView
@end

@implementation GDTAquaTableView

- (void)drawBackgroundInClipRect:(NSRect)clipRect {
    if (!GDTIsTigerAppearance()) {
        [super drawBackgroundInClipRect:clipRect];
        return;
    }
    [NSColor.whiteColor setFill];
    NSRectFill(clipRect);
    CGFloat rowHeight = self.rowHeight + self.intercellSpacing.height;
    if (rowHeight <= 0) return;
    NSInteger first = (NSInteger)floor(NSMinY(clipRect) / rowHeight);
    NSInteger last = (NSInteger)ceil(NSMaxY(clipRect) / rowHeight);
    [GDTSRGB(237, 243, 254, 1) setFill];
    for (NSInteger row = MAX(0, first); row <= last; row++) {
        if (row % 2 == 1) {
            NSRectFill(NSMakeRect(NSMinX(clipRect), row * rowHeight, NSWidth(clipRect), rowHeight));
        }
    }
}

- (void)highlightSelectionInClipRect:(NSRect)clipRect {
    if (!GDTIsTigerAppearance()) {
        [super highlightSelectionInClipRect:clipRect];
        return;
    }
    BOOL active = self.window.isKeyWindow && self.window.firstResponder == self;
    NSGradient *selection = active
        ? [[NSGradient alloc] initWithColorsAndLocations:
            GDTSRGB(93, 154, 230, 1), 0.0, GDTSRGB(42, 105, 207, 1), 1.0, nil]
        : [[NSGradient alloc] initWithColorsAndLocations:
            GDTSRGB(214, 214, 214, 1), 0.0, GDTSRGB(184, 184, 184, 1), 1.0, nil];
    [self.selectedRowIndexes enumerateIndexesUsingBlock:^(NSUInteger row, BOOL *stop) {
        (void)stop;
        NSRect rect = NSIntersectionRect([self rectOfRow:(NSInteger)row], clipRect);
        if (NSIsEmptyRect(rect)) return;
        NSRect rowRect = [self rectOfRow:(NSInteger)row];
        GDTFillTopToBottom([NSBezierPath bezierPathWithRect:rowRect], selection, rowRect);
        [(active ? GDTSRGB(69, 128, 217, 1) : GDTSRGB(170, 170, 170, 1)) setFill];
        NSRectFill(GDTTopSlice(rowRect, 1));
    }];
}

@end

NSTableView *GDTMakeTableView(NSRect frame) {
    return [[GDTAquaTableView alloc] initWithFrame:frame];
}

#pragma mark - Windows

static void GDTRestyleView(NSView *view, BOOL tiger) {
    if ([view isKindOfClass:NSTextField.class]) {
        NSTextField *field = (NSTextField *)view;
        field.font = GDTFontMatchingAppearance(field.font);
        if (field.bezeled && field.editable) {
            field.bezelStyle = tiger ? NSTextFieldSquareBezel : NSTextFieldRoundedBezel;
        }
    } else if ([view isKindOfClass:NSControl.class] && ![view isKindOfClass:NSTableView.class]) {
        NSControl *control = (NSControl *)view;
        if (control.font) control.font = GDTFontMatchingAppearance(control.font);
    } else if ([view isKindOfClass:NSTableView.class]) {
        for (NSTableColumn *column in ((NSTableView *)view).tableColumns) {
            NSCell *cell = column.dataCell;
            if ([cell isKindOfClass:NSCell.class] && cell.font) {
                cell.font = GDTFontMatchingAppearance(cell.font);
            }
            column.headerCell.font = GDTFontMatchingAppearance(column.headerCell.font);
        }
    }
    for (NSView *subview in view.subviews) {
        GDTRestyleView(subview, tiger);
    }
    if ([view respondsToSelector:@selector(gdt_applyAppearance)]) {
        [(id<GDTAppearanceAware>)view gdt_applyAppearance];
    }
    view.needsDisplay = YES;
}

void GDTApplyAppearanceToWindow(NSWindow *window) {
    if (!window) return;
    BOOL tiger = GDTIsTigerAppearance();
    window.appearance = tiger ? [NSAppearance appearanceNamed:NSAppearanceNameAqua] : nil;
    if (window.isOpaque) {
        window.backgroundColor = tiger ? GDTPinstripeColor() : NSColor.windowBackgroundColor;
    }
    if (window.contentView) {
        GDTRestyleView(window.contentView, tiger);
    }
    [window invalidateShadow];
}

#pragma mark - Status pictures

static void GDTDrawGlyphShadowed(void (^draw)(void)) {
    [NSGraphicsContext saveGraphicsState];
    NSShadow *shadow = [[NSShadow alloc] init];
    shadow.shadowColor = [NSColor colorWithWhite:0 alpha:0.40];
    shadow.shadowOffset = NSMakeSize(0, -0.8);
    shadow.shadowBlurRadius = 1.0;
    [shadow set];
    draw();
    [NSGraphicsContext restoreGraphicsState];
}

static NSArray<NSColor *> *GDTOrbPalette(NSString *status) {
    if ([status isEqualToString:@"success"]) {
        return @[GDTSRGB(214, 255, 184, 1), GDTSRGB(63, 174, 28, 1), GDTSRGB(29, 106, 7, 1), GDTSRGB(27, 90, 8, 1)];
    }
    if ([status isEqualToString:@"failure"]) {
        return @[GDTSRGB(255, 196, 184, 1), GDTSRGB(224, 50, 30, 1), GDTSRGB(138, 18, 4, 1), GDTSRGB(116, 14, 4, 1)];
    }
    if ([status isEqualToString:@"cancelled"] || [status isEqualToString:@"interrupted"]) {
        return @[GDTSRGB(255, 236, 170, 1), GDTSRGB(240, 160, 26, 1), GDTSRGB(154, 90, 0, 1), GDTSRGB(130, 76, 0, 1)];
    }
    if ([status isEqualToString:@"running"]) {
        return @[GDTSRGB(214, 236, 255, 1), GDTSRGB(59, 141, 230, 1), GDTSRGB(26, 79, 160, 1), GDTSRGB(23, 63, 134, 1)];
    }
    return @[GDTSRGB(246, 246, 246, 1), GDTSRGB(166, 166, 166, 1), GDTSRGB(94, 94, 94, 1), GDTSRGB(85, 85, 85, 1)];
}

/// Glossy Aqua orb with a white glyph. Unflipped context.
static void GDTDrawTigerOrb(NSString *status, NSRect rect) {
    NSArray<NSColor *> *palette = GDTOrbPalette(status);
    CGFloat s = MIN(NSWidth(rect), NSHeight(rect));
    NSRect orbRect = NSInsetRect(NSMakeRect(NSMidX(rect) - s / 2, NSMidY(rect) - s / 2, s, s), s * 0.04, s * 0.04);
    NSBezierPath *orb = [NSBezierPath bezierPathWithOvalInRect:orbRect];

    [NSGraphicsContext saveGraphicsState];
    NSShadow *shadow = [[NSShadow alloc] init];
    shadow.shadowColor = [NSColor colorWithWhite:0 alpha:0.35];
    shadow.shadowOffset = NSMakeSize(0, -s * 0.03);
    shadow.shadowBlurRadius = s * 0.05;
    [shadow set];
    [palette[2] setFill];
    [orb fill];
    [NSGraphicsContext restoreGraphicsState];

    // Deep color at the rim, glowing toward the bottom like lit gel.
    NSGradient *body = [[NSGradient alloc] initWithColorsAndLocations:
        palette[0], 0.0, palette[1], 0.55, palette[2], 1.0, nil];
    [NSGraphicsContext saveGraphicsState];
    [orb addClip];
    NSPoint glow = NSMakePoint(NSMidX(orbRect), NSMinY(orbRect) + NSHeight(orbRect) * 0.22);
    [body drawFromCenter:glow radius:0 toCenter:NSMakePoint(NSMidX(orbRect), NSMidY(orbRect))
                  radius:NSWidth(orbRect) * 0.62
                 options:NSGradientDrawsAfterEndingLocation];
    [NSGraphicsContext restoreGraphicsState];

    // Specular highlight.
    NSRect highlight = NSMakeRect(NSMinX(orbRect) + NSWidth(orbRect) * 0.18,
                                  NSMinY(orbRect) + NSHeight(orbRect) * 0.50,
                                  NSWidth(orbRect) * 0.64, NSHeight(orbRect) * 0.44);
    NSGradient *gloss = [[NSGradient alloc] initWithColorsAndLocations:
        [NSColor colorWithWhite:1 alpha:0.92], 0.0, [NSColor colorWithWhite:1 alpha:0.10], 1.0, nil];
    [gloss drawInBezierPath:[NSBezierPath bezierPathWithOvalInRect:highlight] angle:-90];

    [palette[3] setStroke];
    orb.lineWidth = MAX(1, s * 0.03);
    [orb stroke];

    CGFloat cx = NSMidX(orbRect), cy = NSMidY(orbRect), r = NSWidth(orbRect) / 2;
    CGFloat line = MAX(1.6, s * 0.11);
    GDTDrawGlyphShadowed(^{
        [NSColor.whiteColor set];
        NSBezierPath *glyph = [NSBezierPath bezierPath];
        glyph.lineWidth = line;
        glyph.lineCapStyle = NSLineCapStyleRound;
        glyph.lineJoinStyle = NSLineJoinStyleRound;
        if ([status isEqualToString:@"success"]) {
            [glyph moveToPoint:NSMakePoint(cx - r * 0.45, cy + r * 0.0)];
            [glyph lineToPoint:NSMakePoint(cx - r * 0.12, cy - r * 0.34)];
            [glyph lineToPoint:NSMakePoint(cx + r * 0.48, cy + r * 0.40)];
            [glyph stroke];
        } else if ([status isEqualToString:@"failure"]) {
            CGFloat d = r * 0.36;
            [glyph moveToPoint:NSMakePoint(cx - d, cy - d)];
            [glyph lineToPoint:NSMakePoint(cx + d, cy + d)];
            [glyph moveToPoint:NSMakePoint(cx + d, cy - d)];
            [glyph lineToPoint:NSMakePoint(cx - d, cy + d)];
            [glyph stroke];
        } else if ([status isEqualToString:@"cancelled"]) {
            CGFloat d = r * 0.34;
            [[NSBezierPath bezierPathWithRoundedRect:NSMakeRect(cx - d, cy - d, 2 * d, 2 * d)
                                             xRadius:d * 0.25 yRadius:d * 0.25] fill];
        } else if ([status isEqualToString:@"skipped"]) {
            CGFloat w = r * 0.22, h = r * 0.80;
            NSRectFill(NSMakeRect(cx - w * 1.6, cy - h / 2, w, h));
            NSRectFill(NSMakeRect(cx + w * 0.6, cy - h / 2, w, h));
        } else if ([status isEqualToString:@"running"]) {
            CGFloat radius = r * 0.46;
            [glyph appendBezierPathWithArcWithCenter:NSMakePoint(cx, cy) radius:radius
                                          startAngle:200 endAngle:340 clockwise:YES];
            [glyph stroke];
            NSBezierPath *other = [NSBezierPath bezierPath];
            other.lineWidth = line;
            other.lineCapStyle = NSLineCapStyleRound;
            [other appendBezierPathWithArcWithCenter:NSMakePoint(cx, cy) radius:radius
                                          startAngle:20 endAngle:160 clockwise:YES];
            [other stroke];
            for (NSNumber *angleValue in @[@340, @160]) {
                CGFloat angle = angleValue.doubleValue * M_PI / 180.0;
                NSPoint tip = NSMakePoint(cx + cos(angle) * radius, cy + sin(angle) * radius);
                CGFloat tangent = angle - M_PI_2;
                CGFloat size = r * 0.30;
                NSBezierPath *head = [NSBezierPath bezierPath];
                [head moveToPoint:NSMakePoint(tip.x + cos(tangent) * size, tip.y + sin(tangent) * size)];
                [head lineToPoint:NSMakePoint(tip.x + cos(angle) * size * 0.7, tip.y + sin(angle) * size * 0.7)];
                [head lineToPoint:NSMakePoint(tip.x - cos(angle) * size * 0.7, tip.y - sin(angle) * size * 0.7)];
                [head closePath];
                [head fill];
            }
        } else {
            NSString *mark = [status isEqualToString:@"interrupted"] ? @"!" : @"?";
            NSDictionary *attributes = @{
                NSFontAttributeName: [NSFont fontWithName:@"LucidaGrande-Bold" size:r * 1.15]
                    ?: [NSFont boldSystemFontOfSize:r * 1.15],
                NSForegroundColorAttributeName: NSColor.whiteColor
            };
            NSSize size = [mark sizeWithAttributes:attributes];
            [mark drawAtPoint:NSMakePoint(cx - size.width / 2, cy - size.height / 2) withAttributes:attributes];
        }
    });
}

static void GDTDrawModernSymbol(NSString *status, NSRect rect) {
    NSString *name = @"questionmark.circle.fill";
    NSColor *tint = NSColor.systemGrayColor;
    if ([status isEqualToString:@"success"]) {
        name = @"checkmark.circle.fill";
        tint = NSColor.systemGreenColor;
    } else if ([status isEqualToString:@"failure"]) {
        name = @"xmark.circle.fill";
        tint = NSColor.systemRedColor;
    } else if ([status isEqualToString:@"cancelled"]) {
        name = @"stop.circle.fill";
        tint = NSColor.systemOrangeColor;
    } else if ([status isEqualToString:@"skipped"]) {
        name = @"pause.circle.fill";
        tint = NSColor.systemGrayColor;
    } else if ([status isEqualToString:@"running"]) {
        name = @"arrow.triangle.2.circlepath.circle.fill";
        tint = NSColor.controlAccentColor;
    } else if ([status isEqualToString:@"interrupted"]) {
        name = @"exclamationmark.triangle.fill";
        tint = NSColor.systemOrangeColor;
    }
    CGFloat side = MIN(NSWidth(rect), NSHeight(rect));
    NSImageSymbolConfiguration *configuration = [[NSImageSymbolConfiguration
        configurationWithPointSize:side * 0.84 weight:NSFontWeightMedium]
        configurationByApplyingConfiguration:
            [NSImageSymbolConfiguration configurationWithPaletteColors:@[NSColor.whiteColor, tint]]];
    NSImage *symbol = [[NSImage imageWithSystemSymbolName:name accessibilityDescription:nil]
        imageWithSymbolConfiguration:configuration];
    if (!symbol) return;
    NSSize size = symbol.size;
    CGFloat scale = MIN(NSWidth(rect) / MAX(size.width, 1), NSHeight(rect) / MAX(size.height, 1));
    scale = MIN(scale, 1.0);
    NSRect target = NSMakeRect(NSMidX(rect) - size.width * scale / 2, NSMidY(rect) - size.height * scale / 2,
                               size.width * scale, size.height * scale);
    [symbol drawInRect:target fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
              fraction:1.0 respectFlipped:YES hints:nil];
}

NSImage *GDTStatusImage(NSString *status, CGFloat size) {
    NSString *key = [status copy] ?: @"unknown";
    BOOL tiger = GDTIsTigerAppearance();
    NSImage *image = [NSImage imageWithSize:NSMakeSize(size, size) flipped:NO
                             drawingHandler:^BOOL(NSRect rect) {
        if (tiger) {
            GDTDrawTigerOrb(key, rect);
        } else {
            GDTDrawModernSymbol(key, rect);
        }
        return YES;
    }];
    image.accessibilityDescription = key;
    return image;
}

void GDTDrawStatusImage(NSString *status, NSRect rect) {
    [GDTStatusImage(status, MIN(NSWidth(rect), NSHeight(rect)))
        drawInRect:rect fromRect:NSZeroRect operation:NSCompositingOperationSourceOver
          fraction:1.0 respectFlipped:YES hints:nil];
}

#pragma mark - Application icon

static NSImage *GDTIconImage(CGFloat size, void (^draw)(void)) {
    return [NSImage imageWithSize:NSMakeSize(size, size) flipped:NO drawingHandler:^BOOL(NSRect rect) {
        [NSGraphicsContext saveGraphicsState];
        NSAffineTransform *scale = [NSAffineTransform transform];
        [scale scaleBy:NSWidth(rect) / 128.0];
        [scale concat];
        draw();
        [NSGraphicsContext restoreGraphicsState];
        return YES;
    }];
}

NSImage *GDTTigerApplicationIcon(CGFloat size) {
    return GDTIconImage(size, ^{ GDTIconDrawTigerPlate(); });
}

NSImage *GDTTigerDriveImage(CGFloat size) {
    return GDTIconImage(size, ^{ GDTIconDrawTigerDrive(); });
}

NSImage *GDTModernApplicationIcon(CGFloat size) {
    return GDTIconImage(size, ^{ GDTIconDrawModern(); });
}

void GDTApplyApplicationIcon(void) {
    // nil restores the bundle icon, which carries the modern artwork.
    NSApp.applicationIconImage = GDTIsTigerAppearance() ? GDTTigerApplicationIcon(512) : nil;
}
