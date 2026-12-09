// Automatic updates: daily check, offer, verified download, handoff to the
// native macOS Installer.app, and a confirmation after restart.
// Included inside @implementation AppDelegate.

static NSString * const GDTUpdateAutomaticChecksKey = @"GDTAutomaticUpdateChecks";
static NSString * const GDTUpdateLastCheckKey = @"GDTUpdateLastAutomaticCheck";
static NSString * const GDTUpdateOfferedVersionKey = @"GDTUpdateOfferedVersion";
static NSTimeInterval const GDTUpdateCheckInterval = 24.0 * 60.0 * 60.0;

- (BOOL)automaticUpdateChecksEnabled {
    id value = [NSUserDefaults.standardUserDefaults objectForKey:GDTUpdateAutomaticChecksKey];
    return value ? [value boolValue] : YES;
}

- (void)toggleAutomaticUpdateChecks:(id)sender {
    (void)sender;
    [NSUserDefaults.standardUserDefaults setBool:![self automaticUpdateChecksEnabled]
                                          forKey:GDTUpdateAutomaticChecksKey];
    [self buildMainMenu];
    if (self.statusItem && self.lastOverviewSnapshot) {
        self.statusItem.menu = [self statusMenuForSnapshot:self.lastOverviewSnapshot];
        self.statusItem.menu.delegate = self;
    }
}

- (NSString *)updateWorkDirectory {
    NSString *caches = NSSearchPathForDirectoriesInDomains(NSCachesDirectory, NSUserDomainMask, YES).firstObject
        ?: [NSHomeDirectory() stringByAppendingPathComponent:@"Library/Caches"];
    return [caches stringByAppendingPathComponent:@"com.commcats.gdrivebackup.tiger/Updates"];
}

- (NSString *)updatePendingVersionPath {
    return [[self updateWorkDirectory] stringByAppendingPathComponent:@"pending-version"];
}

// Only the menu bar agent checks on its own, so one Mac asks GitHub at most
// once a day however many windows are open.
- (void)scheduleAutomaticUpdateChecks {
    if (!self.menubarOnlyMode || self.updateCheckTimer) return;
    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(90 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        [weakSelf runAutomaticUpdateCheckIfDue];
    });
    self.updateCheckTimer = [NSTimer scheduledTimerWithTimeInterval:6.0 * 60.0 * 60.0
                                                             target:self
                                                           selector:@selector(runAutomaticUpdateCheckIfDue)
                                                           userInfo:nil
                                                            repeats:YES];
    self.updateCheckTimer.tolerance = 30.0 * 60.0;
}

- (void)runAutomaticUpdateCheckIfDue {
    if (![self automaticUpdateChecksEnabled] || self.updateChecking || self.updateInstallState.length) return;
    NSDate *last = [NSUserDefaults.standardUserDefaults objectForKey:GDTUpdateLastCheckKey];
    if ([last isKindOfClass:NSDate.class] && -last.timeIntervalSinceNow < GDTUpdateCheckInterval) return;
    self.updateChecking = YES;
    if (!self.updateChecker) self.updateChecker = [[GDTUpdateChecker alloc] init];
    NSString *version = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"0.0.0";
    __weak typeof(self) weakSelf = self;
    [self.updateChecker checkCurrentVersion:version completion:^(NSDictionary *result) {
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (!strongSelf) return;
            strongSelf.updateChecking = NO;
            NSString *status = result[@"status"];
            if ([status isEqualToString:@"unavailable"]) return;  // retry at the next timer tick
            [NSUserDefaults.standardUserDefaults setObject:NSDate.date forKey:GDTUpdateLastCheckKey];
            if (![status isEqualToString:@"updateAvailable"]) return;
            // Offer each version once automatically; the menu always offers it again.
            NSString *offered = [NSUserDefaults.standardUserDefaults stringForKey:GDTUpdateOfferedVersionKey];
            if ([offered isEqualToString:result[@"version"]]) return;
            [NSUserDefaults.standardUserDefaults setObject:result[@"version"] forKey:GDTUpdateOfferedVersionKey];
            [strongSelf presentUpdateResult:result];
        });
    }];
}

- (BOOL)backupIsRunningForUpdate {
    if ([self.lastOverviewSnapshot[@"status"] isEqualToString:@"running"] || self.overviewLaunchPending) return YES;
    NSString *summaryPath = GDTBackupSummaryPathForConfig(GDTReadConfigDictionary());
    return [GDTBackupSummaryStatusAtPath(summaryPath) isEqualToString:@"running"];
}

- (void)setUpdateInstallState:(NSString *)state {
    _updateInstallState = [state copy];
    [self buildMainMenu];
    if (self.statusItem && self.lastOverviewSnapshot) {
        self.statusItem.menu = [self statusMenuForSnapshot:self.lastOverviewSnapshot];
        self.statusItem.menu.delegate = self;
    }
}

- (void)presentUpdateFailure:(NSString *)reason {
    NSString *language = self.language ?: @"en";
    NSDictionary<NSString *, NSString *> *keys = @{
        @"network": @"updateFailedNetwork",
        @"checksum_missing": @"updateFailedChecksum",
        @"checksum_mismatch": @"updateFailedChecksum",
        @"package": @"updateFailedPackage",
        @"unsigned": @"updateFailedSignature",
        @"untrusted_signature": @"updateFailedSignature",
        @"installer": @"updateFailedInstaller"
    };
    NSAlert *alert = [[NSAlert alloc] init];
    alert.messageText = T(language, @"updateFailedTitle");
    alert.informativeText = [NSString stringWithFormat:@"%@ %@",
        T(language, keys[reason] ?: @"updateFailedNetwork"), T(language, @"updateFailedNothingChanged")];
    [alert addButtonWithTitle:T(language, @"done")];
    [alert addButtonWithTitle:T(language, @"updateOpenRelease")];
    [NSApp activateIgnoringOtherApps:YES];
    if ([alert runModal] == NSAlertSecondButtonReturn) [self openOfficialReleasePage:nil];
}

- (void)installUpdateVersion:(NSString *)version {
    if (self.updateInstallState.length) return;
    NSString *language = self.language ?: @"en";
    if ([self backupIsRunningForUpdate]) {
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = T(language, @"updateBusyTitle");
        alert.informativeText = T(language, @"updateBusyMessage");
        [alert addButtonWithTitle:T(language, @"done")];
        [NSApp activateIgnoringOtherApps:YES];
        [alert runModal];
        return;
    }
    self.updateInstallState = @"downloading";
    if (!self.updateDownloader) self.updateDownloader = [[GDTUpdateDownloader alloc] init];
    NSString *directory = [[self updateWorkDirectory] stringByAppendingPathComponent:version];
    __weak typeof(self) weakSelf = self;
    [self.updateDownloader downloadVersion:version toDirectory:directory
                                completion:^(NSString *packagePath, NSString *expectedSHA256, NSString *failureReason) {
        NSString *problem = failureReason;
        if (packagePath && !problem) {
            if (expectedSHA256.length != 64) {
                problem = @"checksum_mismatch";
            } else {
                problem = [weakSelf updatePackageProblemAtPath:packagePath];
                if (!problem && ![GDTSHA256OfFile(packagePath) isEqualToString:expectedSHA256]) {
                    problem = @"checksum_mismatch";
                }
            }
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (problem) {
                strongSelf.updateInstallState = nil;
                [NSFileManager.defaultManager removeItemAtPath:directory error:nil];
                [strongSelf presentUpdateFailure:problem];
                return;
            }
            [strongSelf openVerifiedUpdatePackage:packagePath version:version expectedSHA256:expectedSHA256];
        });
    }];
}

// Runs off the main thread: the package must contain this app and carry the
// project's Apple Developer ID Installer signature.
- (NSString *)updatePackageProblemAtPath:(NSString *)packagePath {
    int status = 0;
    NSString *payload = RunCommand(@"/usr/sbin/pkgutil", @[@"--payload-files", packagePath], nil, &status);
    if (status != 0 ||
        ![payload containsString:@"./Applications/GDrive Backup Tiger.app/Contents/Info.plist"] ||
        ![payload containsString:@"./usr/local/bin/backup-google-drive.sh"]) {
        return @"package";
    }
    NSString *signature = RunCommand(@"/usr/sbin/pkgutil", @[@"--check-signature", packagePath], nil, &status);
    return GDTUpdateSignatureProblem(status, signature ?: @"", GDTUpdateTrustedTeamID);
}

// Opens the verified, Apple-notarized package directly in macOS Installer.app
// (no AppleScript or shell wrapper), so macOS displays the native Developer ID
// certificate and supports Touch ID / Apple Watch without an unsigned-script
// malware warning.
- (void)openVerifiedUpdatePackage:(NSString *)packagePath
                          version:(NSString *)version
                   expectedSHA256:(NSString *)expectedSHA256 {
    NSCharacterSet *hex = [NSCharacterSet characterSetWithCharactersInString:@"0123456789abcdef"];
    struct stat st;
    BOOL validRegularFile = (lstat(packagePath.fileSystemRepresentation, &st) == 0 && S_ISREG(st.st_mode));
    if (!validRegularFile ||
        expectedSHA256.length != 64 ||
        [expectedSHA256 rangeOfCharacterFromSet:hex.invertedSet].location != NSNotFound ||
        ![GDTSHA256OfFile(packagePath) isEqualToString:expectedSHA256]) {
        self.updateInstallState = nil;
        [NSFileManager.defaultManager removeItemAtPath:[self updateWorkDirectory] error:nil];
        [self presentUpdateFailure:@"checksum_mismatch"];
        return;
    }

    NSString *installerAppPath = @"/System/Library/CoreServices/Installer.app";
    BOOL installerIsDir = NO;
    if (![NSFileManager.defaultManager fileExistsAtPath:installerAppPath isDirectory:&installerIsDir] || !installerIsDir) {
        self.updateInstallState = nil;
        [NSFileManager.defaultManager removeItemAtPath:[self updateWorkDirectory] error:nil];
        [self presentUpdateFailure:@"installer"];
        return;
    }

    self.updateInstallState = @"installing";
    self.pendingUpdateVersion = version;
    NSString *pendingPath = [self updatePendingVersionPath];
    [[version stringByAppendingString:@"\n"] writeToFile:pendingPath atomically:YES encoding:NSUTF8StringEncoding error:nil];
    chmod(pendingPath.fileSystemRepresentation, 0600);

    NSURL *packageURL = [NSURL fileURLWithPath:packagePath];
    NSURL *installerURL = [NSURL fileURLWithPath:installerAppPath isDirectory:YES];
    NSWorkspaceOpenConfiguration *configuration = [NSWorkspaceOpenConfiguration configuration];
    configuration.activates = YES;
    configuration.promptsUserIfNeeded = NO;

    __weak typeof(self) weakSelf = self;
    [NSWorkspace.sharedWorkspace openURLs:@[packageURL]
                     withApplicationAtURL:installerURL
                            configuration:configuration
                        completionHandler:^(NSRunningApplication *app, NSError *error) {
        (void)app;
        dispatch_async(dispatch_get_main_queue(), ^{
            typeof(self) strongSelf = weakSelf;
            if (!strongSelf) return;
            if (error) {
                strongSelf.updateInstallState = nil;
                strongSelf.pendingUpdateVersion = nil;
                [NSFileManager.defaultManager removeItemAtPath:[strongSelf updateWorkDirectory] error:nil];
                [strongSelf presentUpdateFailure:@"installer"];
                return;
            }
            [strongSelf.updateResultTimer invalidate];
            strongSelf.updateResultTimer = [NSTimer scheduledTimerWithTimeInterval:2.0
                                                                            target:strongSelf
                                                                          selector:@selector(pollPendingUpdateInstall)
                                                                          userInfo:nil
                                                                           repeats:YES];
        });
    }];
}

- (NSString *)readPendingUpdateVersion {
    NSString *content = [NSString stringWithContentsOfFile:[self updatePendingVersionPath]
                                                  encoding:NSUTF8StringEncoding error:nil];
    if (!content.length || content.length > 64) return nil;
    NSString *trimmed = [content stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    return trimmed.length ? trimmed : nil;
}

- (void)pollPendingUpdateInstall {
    NSString *expectedVersion = self.pendingUpdateVersion;
    if (!expectedVersion.length) {
        [self.updateResultTimer invalidate];
        self.updateResultTimer = nil;
        self.updateInstallState = nil;
        return;
    }
    NSDictionary *installedInfo = [NSDictionary dictionaryWithContentsOfFile:
        @"/Applications/GDrive Backup Tiger.app/Contents/Info.plist"];
    NSString *installedVersion = [installedInfo[@"CFBundleShortVersionString"] isKindOfClass:NSString.class]
        ? installedInfo[@"CFBundleShortVersionString"] : @"";
    if ([installedVersion isEqualToString:expectedVersion]) {
        [self.updateResultTimer invalidate];
        self.updateResultTimer = nil;
        self.updateInstallState = nil;
        self.pendingUpdateVersion = nil;
        // Normally postinstall already restarted the menu bar agent. A window
        // opened by the user still runs on the old binary, so reopen it from
        // the newly installed app.
        [self finishInstalledUpdateRelaunching:YES];
        return;
    }
    if ([NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.apple.installer"].count == 0) {
        [self.updateResultTimer invalidate];
        self.updateResultTimer = nil;
        self.updateInstallState = nil;
        self.pendingUpdateVersion = nil;
        [NSFileManager.defaultManager removeItemAtPath:[self updateWorkDirectory] error:nil];
    }
}

- (void)finishInstalledUpdateRelaunching:(BOOL)relaunch {
    if (!relaunch || self.menubarOnlyMode) return;
    NSURL *appURL = [NSURL fileURLWithPath:@"/Applications/GDrive Backup Tiger.app" isDirectory:YES];
    NSWorkspaceOpenConfiguration *configuration = [NSWorkspaceOpenConfiguration configuration];
    configuration.createsNewApplicationInstance = YES;
    configuration.activates = YES;
    [NSWorkspace.sharedWorkspace openApplicationAtURL:appURL
                                        configuration:configuration
                                    completionHandler:^(NSRunningApplication *app, NSError *error) {
        (void)app;
        (void)error;
        dispatch_async(dispatch_get_main_queue(), ^{
            [NSApp terminate:nil];
        });
    }];
}

// After the restart: confirm a successful update once and clean up the cached
// download. Wait briefly on attempt 0 so macOS Installer.app has finished
// closing its file handle on the package.
- (void)reportInstalledUpdateIfNeeded {
    [self reportInstalledUpdateAttempt:0];
}

- (void)reportInstalledUpdateAttempt:(NSUInteger)attempt {
    NSString *pendingVersion = [self readPendingUpdateVersion];
    if (!pendingVersion.length) return;
    NSString *current = [NSBundle.mainBundle objectForInfoDictionaryKey:@"CFBundleShortVersionString"] ?: @"";
    if ([pendingVersion isEqualToString:current]) {
        if (attempt == 0) {
            __weak typeof(self) weakSelf = self;
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(2 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
                [weakSelf reportInstalledUpdateAttempt:1];
            });
            return;
        }
        [NSFileManager.defaultManager removeItemAtPath:[self updateWorkDirectory] error:nil];
        if (!self.menubarOnlyMode) return;
        NSString *language = self.language ?: @"en";
        NSAlert *alert = [[NSAlert alloc] init];
        alert.messageText = T(language, @"updateInstalledTitle");
        alert.informativeText = [NSString stringWithFormat:T(language, @"updateInstalledMessage"), current];
        [alert addButtonWithTitle:T(language, @"done")];
        [alert addButtonWithTitle:T(language, @"updateWhatsNew")];
        [NSApp activateIgnoringOtherApps:YES];
        if ([alert runModal] == NSAlertSecondButtonReturn) [self openOfficialReleasePage:nil];
        return;
    }
    if ([NSRunningApplication runningApplicationsWithBundleIdentifier:@"com.apple.installer"].count == 0) {
        [NSFileManager.defaultManager removeItemAtPath:[self updateWorkDirectory] error:nil];
    }
}

- (NSString *)updateMenuTitleKey {
    if ([self.updateInstallState isEqualToString:@"downloading"]) return @"updateDownloading";
    if ([self.updateInstallState isEqualToString:@"installing"]) return @"updateInstalling";
    return self.updateChecking ? @"updateChecking" : @"updateCheck";
}

- (NSMenuItem *)automaticUpdateMenuItem {
    NSMenuItem *item = [[NSMenuItem alloc] initWithTitle:T(self.language ?: @"en", @"updateAutomaticChecks")
                                                  action:@selector(toggleAutomaticUpdateChecks:)
                                           keyEquivalent:@""];
    item.target = self;
    item.state = [self automaticUpdateChecksEnabled] ? NSControlStateValueOn : NSControlStateValueOff;
    return item;
}
