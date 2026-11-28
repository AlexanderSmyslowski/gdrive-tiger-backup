#import <Cocoa/Cocoa.h>

NS_ASSUME_NONNULL_BEGIN

// Two looks for every window of the app:
// - Modern (default): current macOS. System font, semantic colors (Light and
//   Dark mode, accent color), cards, native controls, SF Symbols.
// - Tiger: Mac OS X 10.4 (2005). Lucida Grande, pinstripes, inset group
//   boxes, Aqua gel buttons, striped progress bar, always light.
// Everything is drawn in code; no Apple image assets are used.
typedef NS_ENUM(NSInteger, GDTAppearanceStyle) {
    GDTAppearanceStyleModern = 0,
    GDTAppearanceStyleTiger = 1,
};

/// NSUserDefaults key; values "modern" or "tiger". Missing means modern.
FOUNDATION_EXPORT NSString *const GDTAppearanceDefaultsKey;
/// Posted on the main thread after GDTSetAppearance changed the look.
FOUNDATION_EXPORT NSNotificationName const GDTAppearanceDidChangeNotification;

FOUNDATION_EXPORT GDTAppearanceStyle GDTCurrentAppearance(void);
FOUNDATION_EXPORT BOOL GDTIsTigerAppearance(void);
FOUNDATION_EXPORT NSString *GDTAppearanceIdentifier(GDTAppearanceStyle style);
FOUNDATION_EXPORT GDTAppearanceStyle GDTAppearanceStyleFromIdentifier(NSString *_Nullable identifier);
/// Stores the choice and posts GDTAppearanceDidChangeNotification.
FOUNDATION_EXPORT void GDTSetAppearance(GDTAppearanceStyle style);
/// Uses a look for this process only, without touching the defaults
/// (snapshot harness and tests).
FOUNDATION_EXPORT void GDTOverrideAppearanceForProcess(GDTAppearanceStyle style);

#pragma mark - Type and color

/// Lucida Grande in Tiger, the system font in Modern. Weights from
/// semibold up use the bold face in Tiger.
FOUNDATION_EXPORT NSFont *GDTFont(CGFloat size, NSFontWeight weight);
/// The same size and weight in the current look's family. Fonts of other
/// families (for example monospaced) are returned unchanged.
FOUNDATION_EXPORT NSFont *GDTFontMatchingAppearance(NSFont *font);

/// Semantic status colors, resolved when drawn: deep 2005 tones in Tiger,
/// the system colors (Light/Dark aware) in Modern.
FOUNDATION_EXPORT NSColor *GDTSuccessColor(void);
FOUNDATION_EXPORT NSColor *GDTFailureColor(void);
FOUNDATION_EXPORT NSColor *GDTWarningColor(void);
FOUNDATION_EXPORT NSColor *GDTActiveColor(void);
FOUNDATION_EXPORT NSColor *GDTNeutralColor(void);

#pragma mark - Surfaces

/// Window ground: pinstripes in Tiger, windowBackgroundColor in Modern.
FOUNDATION_EXPORT void GDTDrawWindowBackground(NSRect rect);
/// A group: inset box in Tiger, rounded card in Modern.
FOUNDATION_EXPORT void GDTDrawGroupBox(NSRect rect);
/// A hairline between rows of a group, inset like a grouped list.
FOUNDATION_EXPORT void GDTDrawGroupSeparator(NSRect groupRect, CGFloat y);
/// A white list with Tiger's blue zebra rows (Tiger) or a card (Modern).
/// rowEdges holds the y of each row start plus the end.
FOUNDATION_EXPORT void GDTDrawList(NSRect rect, NSArray<NSNumber *> *rowEdges);

#pragma mark - Controls

/// Push button that draws Aqua gel in Tiger and the native bezel in Modern.
FOUNDATION_EXPORT NSButton *GDTMakePushButton(NSRect frame);
/// Makes the button the window's main action (Return key). The look
/// follows the key equivalent: blue gel in Tiger, accent fill in Modern.
FOUNDATION_EXPORT void GDTMakeDefaultButton(NSButton *button);
/// Check box: Aqua gel box in Tiger, native in Modern.
FOUNDATION_EXPORT NSButton *GDTMakeCheckbox(NSRect frame);
/// Editable text field: square white Tiger field, rounded field in Modern.
FOUNDATION_EXPORT NSTextField *GDTMakeTextField(NSRect frame);
/// Pop-up button with Tiger's blue arrow segment, native in Modern.
FOUNDATION_EXPORT NSPopUpButton *GDTMakePopUpButton(NSRect frame);
/// Bar progress indicator: striped glossy Aqua bar in Tiger, native in Modern.
FOUNDATION_EXPORT NSProgressIndicator *GDTMakeProgressBar(NSRect frame);
/// Table with Tiger's blue zebra and selection, native in Modern.
FOUNDATION_EXPORT NSTableView *GDTMakeTableView(NSRect frame);

#pragma mark - Windows

/// Applies the current look to a window and everything in it: forced Aqua
/// in Tiger (Tiger had no dark mode), fonts, field bezels and a redraw.
/// Views that implement -gdt_applyAppearance are asked to restyle too.
FOUNDATION_EXPORT void GDTApplyAppearanceToWindow(NSWindow *window);

@protocol GDTAppearanceAware <NSObject>
- (void)gdt_applyAppearance;
@end

#pragma mark - Images

/// Status picture: glossy Aqua orb in Tiger, SF Symbol in Modern. Statuses:
/// success, failure, cancelled, skipped, running, interrupted, unknown.
FOUNDATION_EXPORT NSImage *GDTStatusImage(NSString *status, CGFloat size);
/// Draws the status picture into rect of the current context.
FOUNDATION_EXPORT void GDTDrawStatusImage(NSString *status, NSRect rect);
/// Tiger's free-standing drive on a light plate, for the Dock.
FOUNDATION_EXPORT NSImage *GDTTigerApplicationIcon(CGFloat size);
/// The free-standing Tiger drive without a plate (window headers).
FOUNDATION_EXPORT NSImage *GDTTigerDriveImage(CGFloat size);
/// The bundle's modern icon artwork drawn in code (snapshots, tests).
FOUNDATION_EXPORT NSImage *GDTModernApplicationIcon(CGFloat size);
/// Dock icon for the current look: Tiger icon, or the bundle icon in Modern.
FOUNDATION_EXPORT void GDTApplyApplicationIcon(void);

NS_ASSUME_NONNULL_END
