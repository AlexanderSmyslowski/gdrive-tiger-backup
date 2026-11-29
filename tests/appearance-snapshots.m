// Renders the main windows in both looks to PNG files, offscreen, so the
// appearance can be reviewed without launching the app:
//   make appearance-snapshots SNAPSHOT_DIR=/path/to/dir
// Not part of `make test`: the pictures depend on the macOS version, its
// fonts and the accent color, so there is nothing stable to compare.
#import "TestApplicationSupport.h"
#import <Cocoa/Cocoa.h>
#import <objc/runtime.h>

#define main GDTApplicationMain
#import "../macos/GDriveBackupTiger/main.m"
#undef main

// Keep every window offscreen and the harness in the background.
@implementation NSWindow (GDTSnapshotOffscreen)
- (void)gdt_snapshotMakeKeyAndOrderFront:(id)sender { (void)sender; }
@end

@implementation NSApplication (GDTSnapshotOffscreen)
- (void)gdt_snapshotActivateIgnoringOtherApps:(BOOL)flag { (void)flag; }
@end

static void SwapMethods(Class cls, SEL original, SEL replacement) {
    method_exchangeImplementations(class_getInstanceMethod(cls, original),
                                   class_getInstanceMethod(cls, replacement));
}

@interface SnapshotSetupDelegate : AppDelegate
@end

@implementation SnapshotSetupDelegate
- (void)refreshMountedNASAllowingTargetAutoSelection:(BOOL)allowAutomaticTargetSelection {
    (void)allowAutomaticTargetSelection;
}
@end

static NSString *OutputDirectory;

static void WritePNG(NSBitmapImageRep *bitmap, NSString *name) {
    NSString *path = [OutputDirectory stringByAppendingPathComponent:name];
    NSData *data = [bitmap representationUsingType:NSBitmapImageFileTypePNG properties:@{}];
    if (![data writeToFile:path atomically:YES]) {
        fprintf(stderr, "could not write %s\n", path.UTF8String);
        exit(1);
    }
    printf("wrote %s\n", path.UTF8String);
}

static void Snapshot(NSView *view, NSString *name) {
    [view layoutSubtreeIfNeeded];
    [view displayIfNeeded];
    NSBitmapImageRep *bitmap = [view bitmapImageRepForCachingDisplayInRect:view.bounds];
    [view cacheDisplayInRect:view.bounds toBitmapImageRep:bitmap];
    WritePNG(bitmap, name);
}

static void SnapshotImage(NSImage *image, CGFloat pixels, NSString *name) {
    NSBitmapImageRep *rep = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL pixelsWide:(NSInteger)pixels pixelsHigh:(NSInteger)pixels
                   bitsPerSample:8 samplesPerPixel:4 hasAlpha:YES isPlanar:NO
                  colorSpaceName:NSCalibratedRGBColorSpace bytesPerRow:0 bitsPerPixel:0];
    rep.size = NSMakeSize(pixels, pixels);
    [NSGraphicsContext saveGraphicsState];
    NSGraphicsContext.currentContext = [NSGraphicsContext graphicsContextWithBitmapImageRep:rep];
    [image drawInRect:NSMakeRect(0, 0, pixels, pixels)];
    [NSGraphicsContext restoreGraphicsState];
    WritePNG(rep, name);
}

static NSWindow *WindowForView(NSView *view, NSString *darkOrNil) {
    NSWindow *window = [[NSWindow alloc] initWithContentRect:view.frame
                                                   styleMask:NSWindowStyleMaskTitled
                                                     backing:NSBackingStoreBuffered
                                                       defer:NO];
    window.releasedWhenClosed = NO;
    window.contentView = view;
    GDTApplyAppearanceToWindow(window);
    if (darkOrNil) window.appearance = [NSAppearance appearanceNamed:darkOrNil];
    return window;
}

static TigerOverviewView *SampleOverview(BOOL running) {
    TigerOverviewView *view = [[TigerOverviewView alloc] initWithFrame:NSMakeRect(0, 0, 620, 520)];
    view.language = @"de";
    if (running) {
        view.lastRunText = T(@"de", @"running");
        view.lastRunDetail = @"Gestartet heute, 16:02";
        view.progressSummary = @"Bereich 3 von 3 · „Shared with me“";
        view.progressPhaseLabel.stringValue = @"Kopieren";
        view.progressDetail = @"12.410 von 29.552 Dateien";
        view.progressPercent = 42;
        view.progressVisible = YES;
        view.status = @"running";
        view.backupButton.enabled = NO;
    } else {
        view.lastRunText = @"Sicherung abgeschlossen.";
        view.lastRunDetail = @"Heute, 16:20 · 43.585 Dateien · 97,3 GB";
        view.status = @"success";
    }
    view.nextRunText = @"Heute um 20:00";
    view.targetText = @"Netzlaufwerk (NAS) · GoogleDrive-Backup";
    view.storageText = @"1,2 TB frei von 2 TB";
    [view.destinationPopup addItemWithTitle:@"Netzlaufwerk (NAS) · GoogleDrive-Backup"];
    [view.destinationPopup addItemWithTitle:@"Samsung PSSD T7 · SSD · USB"];
    view.historyRows = @[
        @{@"key": @"t7", @"title": @"Samsung PSSD T7", @"subtitle": @"SSD · 1 TB · USB · Volume „Backup T7“",
          @"last": @"Heute, 16:20", @"runs": @[]},
        @{@"key": @"nas", @"title": @"NAS · GoogleDrive-Backup", @"subtitle": @"Netzlaufwerk",
          @"last": @"Gestern, 22:05", @"runs": @[]},
        @{@"key": @"wd", @"title": @"WD Elements 2620", @"subtitle": @"HDD · 2 TB · USB · Volume „Archiv“",
          @"last": @"15.11., 18:20", @"failure": @"✕ Fehlgeschlagen 16.11.", @"runs": @[]}
    ];
    return view;
}

static void RenderOverview(NSString *name, NSString *dark, BOOL running) {
    TigerOverviewView *view = SampleOverview(running);
    NSWindow *window = WindowForView(view, dark);
    Snapshot(view, name);
    [window close];
}

static void RenderSetup(NSString *name, NSString *dark) {
    SnapshotSetupDelegate *delegate = [[SnapshotSetupDelegate alloc] init];
    delegate.language = @"de";
    [delegate showSetupWindow];
    NSWindow *window = [delegate valueForKey:@"setupWindow"];
    if (dark) window.appearance = [NSAppearance appearanceNamed:dark];
    Snapshot(window.contentView, name);
    window.delegate = nil;
    [window close];
}

static void RenderSettings(NSString *name, NSString *dark) {
    SnapshotSetupDelegate *delegate = [[SnapshotSetupDelegate alloc] init];
    delegate.language = @"de";
    NSAlert *alert = [delegate settingsAlert];
    [alert layout];
    GDTApplyAppearanceToWindow(alert.window);
    if (dark) alert.window.appearance = [NSAppearance appearanceNamed:dark];
    Snapshot(alert.window.contentView, name);
}

static void RenderProgress(NSString *name, NSString *dark, NSString *terminal) {
    TigerBackupView *view = [[TigerBackupView alloc] initWithFrame:NSMakeRect(0, 0, 392, 198)];
    view.language = @"de";
    view.progressTitle = @"Sichere „Shared with me“";
    view.progressDetail = @"12.410 von 29.552 Dateien";
    view.progressPercent = 42;
    view.terminalStatus = terminal;
    [view.timer invalidate];
    view.timer = nil;
    view.phase = 30;
    NSWindow *window = WindowForView(view, dark);
    window.opaque = NO;
    window.backgroundColor = NSColor.clearColor;
    Snapshot(view, name);
    [window close];
}

static void RenderRestore(NSString *name, NSString *dark) {
    GDTRestoreBrowserView *view = [[GDTRestoreBrowserView alloc] initWithFrame:NSMakeRect(0, 0, 820, 560)];
    view.language = @"de";
    view.entries = @[
        @{@"name": @"My Drive", @"kind": @"directory", @"relativePath": @"My Drive"},
        @{@"name": @"Shared Drives", @"kind": @"directory", @"relativePath": @"Shared Drives"},
        @{@"name": @"Shared with me", @"kind": @"directory", @"relativePath": @"Shared with me"},
        @{@"name": @"Angebot 2026.pdf", @"kind": @"file", @"relativePath": @"Angebot 2026.pdf"}
    ];
    NSWindow *window = WindowForView(view, dark);
    [view.itemsTable selectRowIndexes:[NSIndexSet indexSetWithIndex:1] byExtendingSelection:NO];
    Snapshot(view, name);
    [window close];
}

// Live switch: a window built in one look and restyled in place, the way
// the app applies a change made in the setup window.
static void RenderSwitchedSetup(void) {
    GDTOverrideAppearanceForProcess(GDTAppearanceStyleModern);
    SnapshotSetupDelegate *delegate = [[SnapshotSetupDelegate alloc] init];
    delegate.language = @"de";
    [delegate showSetupWindow];
    NSWindow *window = [delegate valueForKey:@"setupWindow"];
    window.appearance = [NSAppearance appearanceNamed:NSAppearanceNameAqua];
    GDTOverrideAppearanceForProcess(GDTAppearanceStyleTiger);
    [delegate applyAppearanceToOpenWindows];
    Snapshot(window.contentView, @"setup-switched-to-tiger.png");
    window.delegate = nil;
    [window close];
}

static void RenderAll(GDTAppearanceStyle style, NSString *suffix, NSString *dark, BOOL extras) {
    GDTOverrideAppearanceForProcess(style);
    RenderOverview([NSString stringWithFormat:@"overview-%@.png", suffix], dark, NO);
    RenderSetup([NSString stringWithFormat:@"setup-%@.png", suffix], dark);
    RenderSettings([NSString stringWithFormat:@"settings-%@.png", suffix], dark);
    if (!extras) return;
    RenderOverview([NSString stringWithFormat:@"overview-%@-running.png", suffix], dark, YES);
    RenderProgress([NSString stringWithFormat:@"progress-%@.png", suffix], dark, @"");
    RenderProgress([NSString stringWithFormat:@"progress-%@-done.png", suffix], dark, @"success");
    RenderRestore([NSString stringWithFormat:@"restore-%@.png", suffix], dark);
}

int main(int argc, const char *argv[]) {
    @autoreleasepool {
        if (argc != 2) {
            fprintf(stderr, "usage: appearance-snapshots <output directory>\n");
            return 64;
        }
        OutputDirectory = [NSString stringWithUTF8String:argv[1]];
        [NSFileManager.defaultManager createDirectoryAtPath:OutputDirectory
                                withIntermediateDirectories:YES attributes:nil error:nil];
        GDTInitializeAccessoryTestApplication();
        SwapMethods(NSWindow.class, @selector(makeKeyAndOrderFront:),
                    @selector(gdt_snapshotMakeKeyAndOrderFront:));
        SwapMethods(NSApplication.class, @selector(activateIgnoringOtherApps:),
                    @selector(gdt_snapshotActivateIgnoringOtherApps:));

        // A sample configuration keeps the real one out of the setup window.
        NSString *config = [NSTemporaryDirectory() stringByAppendingPathComponent:
            [NSString stringWithFormat:@"gdrive-appearance-snapshot-%@", NSUUID.UUID.UUIDString]];
        [@"GDRIVE_BACKUP_TARGET=nas\nGDRIVE_BACKUP_SCHEDULE=daily\n"
         "GDRIVE_BACKUP_NAS_URL=smb://nas.local/Backup\nGDRIVE_BACKUP_NAS_MOUNT=/Volumes/Backup\n"
            writeToFile:config atomically:YES encoding:NSUTF8StringEncoding error:nil];
        setenv("GDRIVE_BACKUP_CONFIG", config.UTF8String, 1);

        RenderAll(GDTAppearanceStyleModern, @"modern-light", NSAppearanceNameAqua, YES);
        RenderAll(GDTAppearanceStyleModern, @"modern-dark", NSAppearanceNameDarkAqua, YES);
        RenderAll(GDTAppearanceStyleTiger, @"tiger", nil, YES);
        RenderSwitchedSetup();
        SnapshotImage(GDTModernApplicationIcon(512), 512, @"icon-modern.png");
        SnapshotImage(GDTTigerApplicationIcon(512), 512, @"icon-tiger.png");
        [NSFileManager.defaultManager removeItemAtPath:config error:nil];
    }
    return 0;
}
