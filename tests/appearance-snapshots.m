// Renders the main windows in both looks to PNG files, offscreen, so the
// appearance can be reviewed without launching the app:
//   make appearance-snapshots SNAPSHOT_DIR=/path/to/dir [SNAPSHOT_LANGUAGE=en]
// SNAPSHOT_LANGUAGE picks the app language (default de); English renders
// the sample data of the README pictures. Pictures are always 2x.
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
static NSString *Language = @"de";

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
    // Always 2x, whatever screen the harness runs on.
    NSSize size = view.bounds.size;
    NSBitmapImageRep *bitmap = [[NSBitmapImageRep alloc]
        initWithBitmapDataPlanes:NULL pixelsWide:(NSInteger)(size.width * 2)
                      pixelsHigh:(NSInteger)(size.height * 2) bitsPerSample:8 samplesPerPixel:4
                        hasAlpha:YES isPlanar:NO colorSpaceName:NSCalibratedRGBColorSpace
                     bytesPerRow:0 bitsPerPixel:0];
    bitmap.size = size;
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

// Sample data in the snapshot language: German, or the English data of
// the README pictures for every other language.
static NSDictionary<NSString *, id> *SampleData(void) {
    if ([Language isEqualToString:@"de"]) {
        NSArray *runs = @[
            @{@"symbol": @"✓", @"status": @"success", @"text": @"Gestern, 22:05 · Dauer 1 Std. 5 Min."},
            @{@"symbol": @"✓", @"status": @"success", @"text": @"25.11., 22:10 · Dauer 1 Std. 10 Min."},
            @{@"symbol": @"✓", @"status": @"success", @"text": @"24.11., 21:46 · Dauer 46 Min."},
            @{@"symbol": @"✕", @"status": @"failure", @"text": @"23.11., 21:55 · Dauer 55 Min. · fehlgeschlagen"},
            @{@"symbol": @"✓", @"status": @"success", @"text": @"22.11., 21:51 · Dauer 51 Min."}
        ];
        return @{
            @"done": @"Sicherung abgeschlossen.", @"doneDetail": @"Heute, 16:20 · 43.585 Dateien · 97,3 GB",
            @"started": @"Gestartet heute, 16:02", @"area": @"Bereich 3 von 3 · „Shared with me“",
            @"phase": @"Kopieren", @"files": @"12.410 von 29.552 Dateien",
            @"next": @"Heute um 20:00", @"target": @"Netzlaufwerk (NAS) · GoogleDrive-Backup",
            @"storage": @"1,2 TB frei von 2 TB",
            @"choices": @[@"Netzlaufwerk (NAS) · GoogleDrive-Backup", @"Samsung PSSD T7 · SSD · USB"],
            @"rows": @[
                @{@"key": @"t7", @"title": @"Samsung PSSD T7", @"subtitle": @"SSD · 1 TB · USB · Volume „Backup T7“",
                  @"last": @"Zuletzt abgeschlossen: Heute, 16:20", @"runs": @[]},
                @{@"key": @"nas", @"title": @"NAS · GoogleDrive-Backup", @"subtitle": @"Netzlaufwerk",
                  @"last": @"Zuletzt abgeschlossen: Gestern, 22:05", @"runs": runs},
                @{@"key": @"wd", @"title": @"WD Elements 2620", @"subtitle": @"HDD · 2 TB · USB · Volume „Archiv“",
                  @"last": @"Zuletzt abgeschlossen: 15.11., 18:20", @"runs": @[]}
            ]
        };
    }
    NSArray *runs = @[
        @{@"symbol": @"✓", @"status": @"success", @"text": @"Yesterday, 10:05PM · took 1 hr, 5 min"},
        @{@"symbol": @"✓", @"status": @"success", @"text": @"11/25, 10:10PM · took 1 hr, 10 min"},
        @{@"symbol": @"✓", @"status": @"success", @"text": @"11/24, 9:46PM · took 46 min"},
        @{@"symbol": @"✓", @"status": @"success", @"text": @"11/23, 10:18PM · took 48 min"},
        @{@"symbol": @"✕", @"status": @"failure", @"text": @"11/23, 9:55PM · took 55 min · failed"},
        @{@"symbol": @"✓", @"status": @"success", @"text": @"11/22, 9:51PM · took 51 min"},
        @{@"symbol": @"✓", @"status": @"success", @"text": @"11/21, 9:50PM · took 50 min"},
        @{@"symbol": @"✓", @"status": @"success", @"text": @"11/20, 9:53PM · took 53 min"}
    ];
    return @{
        @"done": @"Backup completed.", @"doneDetail": @"Today, 4:20PM",
        @"started": @"Started today, 4:02PM", @"area": @"Area 3 of 3 · “Shared with me”",
        @"phase": @"Copying", @"files": @"12,410 of 29,552 files",
        @"next": @"Nov 27, 2026 at 8:00PM", @"target": @"Network drive (NAS) · GoogleDrive-Backup",
        @"storage": @"1.2 TB free of 2 TB",
        @"choices": @[@"Network drive (NAS) · GoogleDrive-Backup", @"Samsung PSSD T7 · SSD · USB"],
        @"rows": @[
            @{@"key": @"t7", @"title": @"Samsung PSSD T7", @"subtitle": @"SSD · 1 TB · USB · Volume “Backup T7”",
              @"last": @"Last completed: Today, 4:20PM", @"runs": @[]},
            @{@"key": @"nas", @"title": @"NAS · GoogleDrive-Backup", @"subtitle": @"Network drive",
              @"last": @"Last completed: Yesterday, 10:05PM", @"runs": runs},
            @{@"key": @"wd", @"title": @"WD Elements 2620", @"subtitle": @"HDD · 2 TB · USB · Volume “Archive”",
              @"last": @"Last completed: 11/15, 6:20PM", @"runs": @[]}
        ]
    };
}

static TigerOverviewView *SampleOverview(BOOL running, BOOL expanded) {
    NSDictionary<NSString *, id> *sample = SampleData();
    TigerOverviewView *view = [[TigerOverviewView alloc] initWithFrame:NSMakeRect(0, 0, 620, 520)];
    view.language = Language;
    if (running) {
        view.lastRunText = T(Language, @"running");
        view.lastRunDetail = sample[@"started"];
        view.progressSummary = sample[@"area"];
        view.progressPhaseLabel.stringValue = sample[@"phase"];
        view.progressDetail = sample[@"files"];
        view.progressPercent = 42;
        view.progressVisible = YES;
        view.status = @"running";
        view.backupButton.enabled = NO;
    } else {
        view.lastRunText = sample[@"done"];
        view.lastRunDetail = sample[@"doneDetail"];
        view.status = @"success";
    }
    view.nextRunText = sample[@"next"];
    view.targetText = sample[@"target"];
    view.storageText = sample[@"storage"];
    for (NSString *choice in sample[@"choices"]) [view.destinationPopup addItemWithTitle:choice];
    view.historyRows = sample[@"rows"];
    // The NAS row, expanded to its last runs with date, duration and outcome.
    if (expanded) [view toggleHistoryRowAtIndex:1];
    return view;
}

static void RenderOverview(NSString *name, NSString *dark, BOOL running, BOOL expanded) {
    TigerOverviewView *view = SampleOverview(running, expanded);
    NSWindow *window = WindowForView(view, dark);
    Snapshot(view, name);
    [window close];
}

static void RenderSetup(NSString *name, NSString *dark) {
    SnapshotSetupDelegate *delegate = [[SnapshotSetupDelegate alloc] init];
    delegate.language = Language;
    [delegate showSetupWindow];
    NSWindow *window = [delegate valueForKey:@"setupWindow"];
    if (dark) window.appearance = [NSAppearance appearanceNamed:dark];
    Snapshot(window.contentView, name);
    window.delegate = nil;
    [window close];
}

static void RenderSettings(NSString *name, NSString *dark) {
    SnapshotSetupDelegate *delegate = [[SnapshotSetupDelegate alloc] init];
    delegate.language = Language;
    NSAlert *alert = [delegate settingsAlert];
    [alert layout];
    GDTApplyAppearanceToWindow(alert.window);
    if (dark) alert.window.appearance = [NSAppearance appearanceNamed:dark];
    Snapshot(alert.window.contentView, name);
}

static void RenderProgress(NSString *name, NSString *dark, NSString *terminal) {
    TigerBackupView *view = [[TigerBackupView alloc] initWithFrame:NSMakeRect(0, 0, 392, 198)];
    view.language = Language;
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
    view.language = Language;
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
    delegate.language = Language;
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
    RenderOverview([NSString stringWithFormat:@"overview-%@.png", suffix], dark, NO, NO);
    RenderOverview([NSString stringWithFormat:@"overview-%@-history.png", suffix], dark, NO, YES);
    RenderSetup([NSString stringWithFormat:@"setup-%@.png", suffix], dark);
    RenderSettings([NSString stringWithFormat:@"settings-%@.png", suffix], dark);
    if (!extras) return;
    RenderOverview([NSString stringWithFormat:@"overview-%@-running.png", suffix], dark, YES, NO);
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
        NSString *language = NSProcessInfo.processInfo.environment[@"SNAPSHOT_LANGUAGE"];
        if (language.length) {
            if (![SupportedLanguageCodes() containsObject:language]) {
                fprintf(stderr, "unknown SNAPSHOT_LANGUAGE %s\n", language.UTF8String);
                return 64;
            }
            Language = language;
        }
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
