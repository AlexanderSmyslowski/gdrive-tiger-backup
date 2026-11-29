#import "SetupHealthSupport.h"
#include <errno.h>
#include <fcntl.h>
#include <signal.h>
#include <stdlib.h>
#include <sys/file.h>
#include <sys/stat.h>
#include <unistd.h>

static NSDictionary<NSString *, id> *GDTSetupRow(NSString *status,
                                                  NSString *detailKey,
                                                  NSDictionary<NSString *, id> *extra) {
    NSMutableDictionary<NSString *, id> *row = [@{
        @"status": status,
        @"detailKey": detailKey
    } mutableCopy];
    if (extra) {
        [row addEntriesFromDictionary:extra];
    }
    return row;
}

static NSString *GDTNormalizedRemote(NSString *remote) {
    NSString *normalized = [remote ?: @"gdrive"
        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceAndNewlineCharacterSet];
    while ([normalized hasSuffix:@":"]) {
        normalized = [normalized substringToIndex:normalized.length - 1];
    }
    return normalized.length ? normalized : @"gdrive";
}

static BOOL GDTEncryptedAPFSDestinationIsValid(NSDictionary<NSString *, id> *result,
                                               NSString *destinationPath) {
    if ([result[@"status"] integerValue] != 0 ||
        ![result[@"output"] isKindOfClass:NSString.class]) {
        return NO;
    }
    NSData *data = [result[@"output"] dataUsingEncoding:NSUTF8StringEncoding];
    NSDictionary<NSString *, id> *plist = [NSPropertyListSerialization
        propertyListWithData:data ?: NSData.data
                     options:NSPropertyListImmutable
                      format:nil
                       error:nil];
    if (![plist isKindOfClass:NSDictionary.class]) {
        return NO;
    }

    NSString *configured = destinationPath.stringByStandardizingPath;
    NSString *mountPoint = [plist[@"MountPoint"] isKindOfClass:NSString.class]
        ? [plist[@"MountPoint"] stringByStandardizingPath]
        : @"";
    if ([NSFileManager.defaultManager fileExistsAtPath:configured]) {
        configured = configured.stringByResolvingSymlinksInPath;
    }
    if ([NSFileManager.defaultManager fileExistsAtPath:mountPoint]) {
        mountPoint = mountPoint.stringByResolvingSymlinksInPath;
    }

    return [plist[@"FilesystemType"] isEqual:@"apfs"] &&
        [plist[@"Encryption"] boolValue] &&
        ![plist[@"Locked"] boolValue] &&
        [mountPoint isEqualToString:configured] &&
        [plist[@"VolumeUUID"] isKindOfClass:NSString.class] &&
        [plist[@"VolumeUUID"] length] > 0 &&
        [plist[@"DeviceIdentifier"] isKindOfClass:NSString.class] &&
        [plist[@"DeviceIdentifier"] length] > 0;
}

static BOOL GDTNetworkMountIsValid(NSDictionary<NSString *, id> *result,
                                   NSString *destinationPath) {
    if ([result[@"status"] integerValue] != 0 ||
        ![result[@"output"] isKindOfClass:NSString.class] ||
        [result[@"output"] length] > 64 * 1024 || !destinationPath.length) {
        return NO;
    }
    NSString *expected = destinationPath.stringByStandardizingPath;
    for (NSString *line in [result[@"output"]
            componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSRange optionsStart = [line rangeOfString:@" (" options:NSBackwardsSearch];
        NSRange on = optionsStart.location == NSNotFound
            ? NSMakeRange(NSNotFound, 0)
            : [line rangeOfString:@" on " options:NSBackwardsSearch
                            range:NSMakeRange(0, optionsStart.location)];
        if (on.location == NSNotFound || optionsStart.location == NSNotFound) continue;
        NSString *mountPath = [[line substringWithRange:NSMakeRange(
            NSMaxRange(on), optionsStart.location - NSMaxRange(on))] stringByStandardizingPath];
        NSString *options = [line substringFromIndex:NSMaxRange(optionsStart)];
        NSString *filesystem = [[options componentsSeparatedByString:@","] firstObject];
        if ([mountPath isEqualToString:expected] &&
            [@[@"smbfs", @"afpfs", @"nfs"] containsObject:filesystem]) {
            return YES;
        }
    }
    return NO;
}

static BOOL GDTSetupRemoteNameIsSafe(NSString *remoteName) {
    if (!remoteName.length || remoteName.length > 64) return NO;
    NSRegularExpression *expression = [NSRegularExpression
        regularExpressionWithPattern:@"^[A-Za-z0-9][A-Za-z0-9_-]{0,63}$"
                             options:0 error:nil];
    return [expression numberOfMatchesInString:remoteName options:0
                                          range:NSMakeRange(0, remoteName.length)] == 1;
}

/// Key/value pairs of exactly one `rclone config show <remote>` section, or
/// nil when the output is missing, oversized, ambiguous or for another remote.
static NSDictionary<NSString *, NSString *> *GDTRcloneConfigSection(
    NSDictionary<NSString *, id> *result, NSString *remoteName) {
    if ([result[@"status"] integerValue] != 0 ||
        ![result[@"output"] isKindOfClass:NSString.class] ||
        [result[@"output"] length] > 64 * 1024 ||
        !GDTSetupRemoteNameIsSafe(remoteName)) {
        return nil;
    }
    NSMutableDictionary<NSString *, NSString *> *values = [NSMutableDictionary dictionary];
    BOOL sawExpectedSection = NO;
    for (NSString *rawLine in [result[@"output"]
            componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
        NSString *line = [rawLine stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (!line.length || [line hasPrefix:@"#"] || [line hasPrefix:@";"]) continue;
        if ([line hasPrefix:@"["] && [line hasSuffix:@"]"]) {
            NSString *section = [line substringWithRange:NSMakeRange(1, line.length - 2)];
            if (sawExpectedSection || ![section isEqualToString:remoteName]) return nil;
            sawExpectedSection = YES;
            continue;
        }
        NSRange separator = [line rangeOfString:@"="];
        if (!sawExpectedSection || separator.location == NSNotFound) return nil;
        NSString *key = [[line substringToIndex:separator.location]
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        NSString *value = [[line substringFromIndex:NSMaxRange(separator)]
            stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
        if (!key.length || values[key]) return nil;
        values[key] = value ?: @"";
    }
    return sawExpectedSection ? values : nil;
}

static BOOL GDTRcloneCryptConfigIsValid(NSDictionary<NSString *, id> *result,
                                        NSString *remoteName,
                                        NSString *destinationPath) {
    NSDictionary<NSString *, NSString *> *values = GDTRcloneConfigSection(result, remoteName);
    if (!values || !destinationPath.length) {
        return NO;
    }
    NSString *configuredRoot = [values[@"remote"] stringByStandardizingPath];
    NSString *expectedRoot = destinationPath.stringByStandardizingPath;
    if ([NSFileManager.defaultManager fileExistsAtPath:configuredRoot]) {
        configuredRoot = configuredRoot.stringByResolvingSymlinksInPath;
    }
    if ([NSFileManager.defaultManager fileExistsAtPath:expectedRoot]) {
        expectedRoot = expectedRoot.stringByResolvingSymlinksInPath;
    }
    return [values[@"type"] isEqualToString:@"crypt"] &&
        [configuredRoot isEqualToString:expectedRoot] && values[@"password"].length > 0 &&
        values[@"password2"].length > 0 &&
        [[values[@"filename_encryption"] lowercaseString] isEqualToString:@"standard"] &&
        [[values[@"directory_name_encryption"] lowercaseString] isEqualToString:@"true"] &&
        [[values[@"no_data_encryption"] lowercaseString] isEqualToString:@"false"] &&
        [[values[@"show_mapping"] lowercaseString] isEqualToString:@"false"];
}

static NSString *GDTExecutablePath(NSString *command) {
    if (!command.length ||
        [command rangeOfCharacterFromSet:NSCharacterSet.newlineCharacterSet].location != NSNotFound) {
        return nil;
    }
    if ([command containsString:@"/"]) {
        return [NSFileManager.defaultManager isExecutableFileAtPath:command] ? command : nil;
    }

    NSMutableOrderedSet<NSString *> *directories = [NSMutableOrderedSet orderedSet];
    const char *pathValue = getenv("PATH");
    if (pathValue) {
        NSString *path = [NSString stringWithUTF8String:pathValue] ?: @"";
        for (NSString *directory in [path componentsSeparatedByString:@":"]) {
            if (directory.length) {
                [directories addObject:directory];
            }
        }
    }
    [directories addObjectsFromArray:@[
        @"/opt/homebrew/bin", @"/usr/local/bin", @"/usr/bin",
        @"/bin", @"/usr/sbin", @"/sbin",
        // Tools shipped by the installer, used when Homebrew has none.
        @"/usr/local/libexec/gdrive-tiger-backup/bin"
    ]];
    for (NSString *directory in directories) {
        NSString *candidate = [directory stringByAppendingPathComponent:command];
        if ([NSFileManager.defaultManager isExecutableFileAtPath:candidate]) {
            return candidate;
        }
    }
    return nil;
}

static NSDictionary<NSString *, id> *GDTRunSetupCommand(NSString *command,
                                                         NSArray<NSString *> *arguments,
                                                         NSTimeInterval commandTimeout,
                                                         BOOL interactive) {
    NSString *launchPath = GDTExecutablePath(command);
    if (!launchPath.length) {
        return @{@"status": @127, @"output": @"", @"timedOut": @NO};
    }

    NSTask *task = [[NSTask alloc] init];
    task.launchPath = launchPath;
    task.arguments = arguments ?: @[];
    NSPipe *outputPipe = NSPipe.pipe;
    task.standardOutput = outputPipe;
    task.standardError = NSFileHandle.fileHandleWithNullDevice;

    @try {
        [task launch];
    } @catch (NSException *exception) {
        (void)exception;
        return @{@"status": @127, @"output": @"", @"timedOut": @NO};
    }

    NSFileHandle *outputHandle = outputPipe.fileHandleForReading;
    NSMutableData *capturedOutput = [NSMutableData data];
    dispatch_group_t readerGroup = dispatch_group_create();
    dispatch_group_async(readerGroup,
                         dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
        @try {
            while (YES) {
                NSData *chunk = outputHandle.availableData;
                if (!chunk.length) {
                    break;
                }
                // Keep enough data for every supported health probe while
                // continuing to drain excess output so the child cannot block.
                @synchronized (capturedOutput) {
                    static const NSUInteger maximumCapturedBytes = 1024 * 1024;
                    NSUInteger remaining = maximumCapturedBytes > capturedOutput.length
                        ? maximumCapturedBytes - capturedOutput.length : 0;
                    if (remaining > 0) {
                        NSUInteger length = MIN(remaining, chunk.length);
                        [capturedOutput appendData:
                            [chunk subdataWithRange:NSMakeRange(0, length)]];
                    }
                }
            }
        } @catch (NSException *exception) {
            (void)exception;
        }
    });

    // Health probes stay bounded to 20 seconds; only the explicit,
    // user-started Google sign-in may wait longer for the browser consent.
    NSTimeInterval effectiveTimeout = commandTimeout > 0.0
        ? (interactive ? commandTimeout : MIN(commandTimeout, 20.0)) : 20.0;
    NSDate *deadline = [NSDate dateWithTimeIntervalSinceNow:effectiveTimeout];
    while (task.running && [deadline timeIntervalSinceNow] > 0) {
        [NSThread sleepForTimeInterval:0.05];
    }
    BOOL timedOut = task.running;
    if (timedOut) {
        [task terminate];
        NSTimeInterval terminationGrace = MIN(2.0, MAX(0.1, effectiveTimeout));
        NSDate *terminationDeadline =
            [NSDate dateWithTimeIntervalSinceNow:terminationGrace];
        while (task.running && [terminationDeadline timeIntervalSinceNow] > 0) {
            [NSThread sleepForTimeInterval:0.05];
        }
        if (task.running && task.processIdentifier > 0) {
            kill(task.processIdentifier, SIGKILL);
        }
        NSDate *killDeadline = [NSDate dateWithTimeIntervalSinceNow:0.5];
        while (task.running && [killDeadline timeIntervalSinceNow] > 0) {
            [NSThread sleepForTimeInterval:0.05];
        }
    }
    if (task.running) {
        // A child stuck below userspace must not keep the setup check in-flight.
        // Retain and reap it away from the caller if even SIGKILL is delayed.
        NSTask *taskToReap = task;
        dispatch_async(dispatch_get_global_queue(QOS_CLASS_UTILITY, 0), ^{
            [taskToReap waitUntilExit];
        });
    } else {
        [task waitUntilExit];
    }

    if (dispatch_group_wait(readerGroup,
            dispatch_time(DISPATCH_TIME_NOW, 2 * NSEC_PER_SEC)) != 0) {
        @try {
            [outputHandle closeFile];
        } @catch (NSException *exception) {
            (void)exception;
        }
        dispatch_group_wait(readerGroup,
            dispatch_time(DISPATCH_TIME_NOW, 1 * NSEC_PER_SEC));
    }
    NSData *outputData = nil;
    @synchronized (capturedOutput) {
        outputData = [capturedOutput copy];
    }
    NSString *output = [[NSString alloc] initWithData:outputData
                                             encoding:NSUTF8StringEncoding] ?: @"";
    return @{
        @"status": timedOut ? @124 : @(task.terminationStatus),
        @"output": output,
        @"timedOut": @(timedOut)
    };
}

static const NSTimeInterval GDTInteractiveTimeout = 600.0;

NSString *GDTSetupInstallCommand(BOOL homebrewAvailable, NSArray<NSString *> *missingCommands) {
    NSMutableArray<NSString *> *packages = [NSMutableArray array];
    for (NSString *command in missingCommands ?: @[]) {
        if ([@[@"rclone", @"flock", @"jq"] containsObject:command] &&
            ![packages containsObject:command]) {
            [packages addObject:command];
        }
    }
    if (!packages.count) {
        [packages addObjectsFromArray:@[@"rclone", @"jq"]];
    }
    NSString *install = [@"brew install " stringByAppendingString:
        [packages componentsJoinedByString:@" "]];
    if (homebrewAvailable) {
        return install;
    }
    return [NSString stringWithFormat:
        @"/bin/bash -c \"$(curl -fsSL https://raw.githubusercontent.com/Homebrew/install/HEAD/install.sh)\" && "
        @"eval \"$(/opt/homebrew/bin/brew shellenv 2>/dev/null || /usr/local/bin/brew shellenv)\" && %@",
        install];
}

static BOOL GDTMatchesPattern(NSString *value, NSString *pattern) {
    if (![value isKindOfClass:NSString.class] || !value.length) return NO;
    NSRegularExpression *expression = [NSRegularExpression
        regularExpressionWithPattern:pattern options:0 error:nil];
    return [expression numberOfMatchesInString:value options:0
                                          range:NSMakeRange(0, value.length)] == 1;
}

NSDictionary<NSString *, NSString *> *GDTGoogleOAuthClientFromJSONData(NSData *data,
                                                                       NSString **reason) {
    if (reason) *reason = @"invalid";
    if (![data isKindOfClass:NSData.class] || !data.length || data.length > 64 * 1024) {
        return nil;
    }
    id json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
    if (![json isKindOfClass:NSDictionary.class]) return nil;
    NSDictionary *client = json[@"installed"];
    if (![client isKindOfClass:NSDictionary.class]) {
        // The console labels other client types "web" etc.; rclone's local
        // browser sign-in only works with a Desktop ("installed") client.
        if ([json[@"web"] isKindOfClass:NSDictionary.class] && reason) *reason = @"notDesktop";
        return nil;
    }
    NSString *clientID = client[@"client_id"];
    NSString *clientSecret = client[@"client_secret"];
    if (!GDTMatchesPattern(clientID, @"^[0-9]{1,32}-[a-z0-9]{1,64}\\.apps\\.googleusercontent\\.com$") ||
        !GDTMatchesPattern(clientSecret, @"^[A-Za-z0-9_-]{8,128}$")) {
        return nil;
    }
    if (reason) *reason = nil;
    return @{@"clientID": clientID, @"clientSecret": clientSecret};
}

NSString *GDTNewestGoogleOAuthClientFile(NSString *directory, NSDate *notBefore,
                                         NSFileManager *fileManager) {
    NSFileManager *manager = fileManager ?: NSFileManager.defaultManager;
    NSString *newestPath = nil;
    NSDate *newestDate = nil;
    for (NSString *name in [manager contentsOfDirectoryAtPath:directory error:nil] ?: @[]) {
        if (![name hasPrefix:@"client_secret"] ||
            ![name.pathExtension.lowercaseString isEqualToString:@"json"]) {
            continue;
        }
        NSString *path = [directory stringByAppendingPathComponent:name];
        NSDictionary<NSFileAttributeKey, id> *attributes = [manager attributesOfItemAtPath:path error:nil];
        NSDate *modified = attributes.fileModificationDate;
        if (![attributes.fileType isEqualToString:NSFileTypeRegular] || !modified ||
            (notBefore && [modified compare:notBefore] == NSOrderedAscending)) {
            continue;
        }
        if (!newestDate || [modified compare:newestDate] == NSOrderedDescending) {
            newestDate = modified;
            newestPath = path;
        }
    }
    return newestPath;
}

/// Takes the engine's run lock exclusively without waiting. Returns the open
/// descriptor, -2 when no lock is needed, or -1 when a backup holds it.
static int GDTTakeBackupLock(NSString *path) {
    if (!path.length) return -2;
    int descriptor;
    do {
        descriptor = open(path.fileSystemRepresentation, O_RDWR | O_CREAT | O_CLOEXEC, 0600);
    } while (descriptor < 0 && errno == EINTR);
    if (descriptor < 0) {
        // Without the lock's directory the engine cannot run either.
        return errno == ENOENT ? -2 : -1;
    }
    int lockStatus;
    do {
        lockStatus = flock(descriptor, LOCK_EX | LOCK_NB);
    } while (lockStatus != 0 && errno == EINTR);
    if (lockStatus != 0) {
        close(descriptor);
        return -1;
    }
    return descriptor;
}

static void GDTReleaseBackupLock(int descriptor) {
    if (descriptor >= 0) {
        (void)flock(descriptor, LOCK_UN);
        (void)close(descriptor);
    }
}

/// The configuration file rclone reports: the last line of `rclone config file`.
static NSString *GDTRcloneConfigPathFromResult(NSDictionary<NSString *, id> *result) {
    if ([result[@"status"] integerValue] != 0 || ![result[@"output"] isKindOfClass:NSString.class]) {
        return nil;
    }
    NSString *path = nil;
    for (NSString *line in [result[@"output"] componentsSeparatedByCharactersInSet:
            NSCharacterSet.newlineCharacterSet]) {
        NSString *trimmed = [line stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceCharacterSet];
        if (trimmed.length) path = trimmed;
    }
    return [path hasPrefix:@"/"] ? path : nil;
}

/// YES when the file is an rclone configuration encrypted with a password,
/// which this app must not rewrite as plain text.
static BOOL GDTRcloneConfigIsEncrypted(NSString *path) {
    NSFileHandle *handle = [NSFileHandle fileHandleForReadingAtPath:path];
    NSData *head = [handle readDataOfLength:256];
    [handle closeFile];
    if (!head.length) return NO;
    return [head rangeOfData:[@"RCLONE_ENCRYPT" dataUsingEncoding:NSUTF8StringEncoding]
                     options:0 range:NSMakeRange(0, head.length)].location != NSNotFound;
}

static BOOL GDTRcloneConfigLineIsHeader(NSString *line) {
    NSString *trimmed = [line stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    return [trimmed hasPrefix:@"["] && [trimmed hasSuffix:@"]"];
}

static NSString *GDTRcloneConfigLineKey(NSString *line) {
    NSRange separator = [line rangeOfString:@"="];
    if (separator.location == NSNotFound) return nil;
    NSString *key = [[line substringToIndex:separator.location]
        stringByTrimmingCharactersInSet:NSCharacterSet.whitespaceCharacterSet];
    return key.length ? key : nil;
}

/// The "key = value" lines of section `name` in rclone configuration text.
static NSArray<NSString *> *GDTRcloneConfigSectionLines(NSString *text, NSString *name) {
    NSString *header = [NSString stringWithFormat:@"[%@]", name];
    NSMutableArray<NSString *> *lines = [NSMutableArray array];
    BOOL inside = NO;
    for (NSString *raw in [text componentsSeparatedByString:@"\n"]) {
        NSString *line = [raw stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (GDTRcloneConfigLineIsHeader(line)) {
            inside = [line isEqualToString:header];
            continue;
        }
        if (inside && GDTRcloneConfigLineKey(line) && ![line hasPrefix:@"#"] && ![line hasPrefix:@";"]) {
            [lines addObject:line];
        }
    }
    return lines;
}

/// Configuration text with section `name` replaced by `sectionLines` plus the
/// keys of the old section that the new lines do not set (root_folder_id,
/// team_drive, ...). Every other line, and so every other remote, stays
/// byte for byte. A missing section is appended.
static NSString *GDTRcloneConfigReplacingSection(NSString *text, NSString *name,
                                                 NSArray<NSString *> *sectionLines) {
    NSString *header = [NSString stringWithFormat:@"[%@]", name];
    NSMutableSet<NSString *> *newKeys = [NSMutableSet set];
    for (NSString *line in sectionLines) {
        NSString *key = GDTRcloneConfigLineKey(line);
        if (key) [newKeys addObject:key];
    }
    NSMutableArray<NSString *> *kept = [NSMutableArray array];
    NSMutableArray<NSString *> *output = [NSMutableArray array];
    NSInteger insertAt = -1;
    BOOL inside = NO;
    NSArray<NSString *> *lines = text.length ? [text componentsSeparatedByString:@"\n"] : @[];
    for (NSString *raw in lines) {
        NSString *line = [raw stringByTrimmingCharactersInSet:
            NSCharacterSet.whitespaceAndNewlineCharacterSet];
        if (GDTRcloneConfigLineIsHeader(line)) {
            inside = [line isEqualToString:header];
            if (inside) {
                if (insertAt < 0) insertAt = (NSInteger)output.count;
                continue;
            }
        } else if (inside) {
            NSString *key = GDTRcloneConfigLineKey(line);
            // Kept keys stay exactly as they were written.
            if (key && ![newKeys containsObject:key] && ![line hasPrefix:@"#"] &&
                ![line hasPrefix:@";"] && ![kept containsObject:raw]) {
                [kept addObject:raw];
            }
            continue;
        }
        [output addObject:raw];
    }
    NSMutableArray<NSString *> *section = [NSMutableArray arrayWithObject:header];
    [section addObjectsFromArray:sectionLines];
    [section addObjectsFromArray:kept];
    if (insertAt >= 0) {
        // Keep one blank line before the remote that followed.
        if ((NSUInteger)insertAt < output.count) [section addObject:@""];
        [output replaceObjectsInRange:NSMakeRange((NSUInteger)insertAt, 0) withObjectsFromArray:section];
    } else {
        while (output.count && [output.lastObject length] == 0) [output removeLastObject];
        if (output.count) [output addObject:@""];
        [output addObjectsFromArray:section];
    }
    NSString *joined = [output componentsJoinedByString:@"\n"];
    return [joined hasSuffix:@"\n"] ? joined : [joined stringByAppendingString:@"\n"];
}

/// Writes data to path through a 0600 temporary file in the same folder and
/// a rename, so the file is either the old or the complete new text.
static BOOL GDTWriteFileAtomicallyPrivate(NSData *data, NSString *path) {
    NSString *template = [path stringByAppendingString:@".XXXXXX"];
    char *buffer = strdup(template.fileSystemRepresentation);
    if (!buffer) return NO;
    int descriptor = mkstemp(buffer);
    NSString *temporary = descriptor >= 0
        ? [NSFileManager.defaultManager stringWithFileSystemRepresentation:buffer length:strlen(buffer)] : nil;
    free(buffer);
    if (descriptor < 0) return NO;
    BOOL written = fchmod(descriptor, 0600) == 0;
    const uint8_t *bytes = data.bytes;
    size_t remaining = data.length;
    while (written && remaining > 0) {
        ssize_t count = write(descriptor, bytes, remaining);
        if (count < 0 && errno == EINTR) continue;
        if (count <= 0) {
            written = NO;
            break;
        }
        bytes += count;
        remaining -= (size_t)count;
    }
    written = written && fsync(descriptor) == 0;
    written = close(descriptor) == 0 && written;
    if (!written || rename(temporary.fileSystemRepresentation, path.fileSystemRepresentation) != 0) {
        unlink(temporary.fileSystemRepresentation);
        return NO;
    }
    return YES;
}

/// Writes the sign-in config with the client into a new private file. The
/// secret only ever reaches rclone through this file, never as an argument
/// or in the environment, where other local accounts could read it.
static BOOL GDTWriteSignInConfig(NSString *path, NSString *clientID, NSString *clientSecret) {
    NSData *data = [[NSString stringWithFormat:
        @"[signin]\ntype = drive\nclient_id = %@\nclient_secret = %@\nscope = drive.readonly\n",
        clientID, clientSecret] dataUsingEncoding:NSUTF8StringEncoding];
    int descriptor = open(path.fileSystemRepresentation,
                          O_WRONLY | O_CREAT | O_EXCL | O_NOFOLLOW | O_CLOEXEC, 0600);
    if (descriptor < 0) return NO;
    BOOL written = write(descriptor, data.bytes, data.length) == (ssize_t)data.length;
    return close(descriptor) == 0 && written;
}

@implementation GDTSetupHealthChecker

- (BOOL)homebrewAvailable {
    return self.commandAvailability && self.commandAvailability(@"brew");
}

static NSDictionary<NSString *, id> *GDTConnectResult(NSInteger status, NSString *reason) {
    return @{@"status": @(status), @"reason": reason};
}

- (NSDictionary<NSString *, id> *)connectGoogleDriveForConfig:(NSDictionary<NSString *, NSString *> *)config
                                                      clientID:(NSString *)clientID
                                                  clientSecret:(NSString *)clientSecret {
    GDTSetupCommandRunner interactive = self.interactiveCommandRunner ?: self.commandRunner;
    GDTSetupCommandRunner runner = self.commandRunner;
    NSString *remote = GDTNormalizedRemote(config[@"RCLONE_REMOTE"]);
    NSData *probe = [NSJSONSerialization dataWithJSONObject:@{@"installed": @{
        @"client_id": clientID ?: @"", @"client_secret": clientSecret ?: @""}}
        options:0 error:nil];
    NSCharacterSet *lineBreaks = NSCharacterSet.newlineCharacterSet;
    if (!interactive || !runner || !GDTSetupRemoteNameIsSafe(remote) ||
        !GDTGoogleOAuthClientFromJSONData(probe ?: NSData.data, nil) ||
        [clientID rangeOfCharacterFromSet:lineBreaks].location != NSNotFound ||
        [clientSecret rangeOfCharacterFromSet:lineBreaks].location != NSNotFound) {
        return GDTConnectResult(127, @"invalidClient");
    }

    // The real configuration is rewritten directly, so it must be readable
    // text; a password-encrypted one is refused before the sign-in starts.
    NSString *configPath = GDTRcloneConfigPathFromResult(runner(@"rclone", @[@"config", @"file"]));
    if (!configPath.length) {
        return GDTConnectResult(1, @"updateFailed");
    }
    configPath = configPath.stringByResolvingSymlinksInPath;
    if (GDTRcloneConfigIsEncrypted(configPath)) {
        return GDTConnectResult(1, @"configEncrypted");
    }

    // Sign in on a private copy: the existing remote keeps working until the
    // new client has proven it can read Drive.
    NSString *template = [NSTemporaryDirectory() stringByAppendingPathComponent:@"gdrive-signin.XXXXXX"];
    char *buffer = strdup(template.fileSystemRepresentation);
    char *created = buffer ? mkdtemp(buffer) : NULL;
    NSString *signInDirectory = created
        ? [NSFileManager.defaultManager stringWithFileSystemRepresentation:created length:strlen(created)] : nil;
    free(buffer);
    if (!signInDirectory.length) {
        return GDTConnectResult(1, @"signInFailed");
    }
    NSDictionary<NSString *, id> *(^finish)(NSInteger, NSString *) = ^(NSInteger status, NSString *reason) {
        [NSFileManager.defaultManager removeItemAtPath:signInDirectory error:nil];
        return GDTConnectResult(status, reason);
    };
    NSString *signInConfig = [signInDirectory stringByAppendingPathComponent:@"rclone.conf"];
    if (!GDTWriteSignInConfig(signInConfig, clientID, clientSecret)) {
        return finish(1, @"signInFailed");
    }
    // config_refresh_token defaults to true, so "config update" runs Google's
    // sign-in again and stores the token in the private file. The scope is
    // the only key=value argument; it is not secret.
    NSDictionary<NSString *, id> *signedIn = interactive(@"rclone", @[
        @"--config", signInConfig, @"config", @"update", @"signin", @"scope=drive.readonly"]);
    if ([signedIn[@"status"] integerValue] != 0) {
        return finish(1, @"signInFailed");
    }
    NSDictionary<NSString *, id> *readable = runner(@"rclone", @[
        @"--config", signInConfig, @"about", @"signin:", @"--json"]);
    NSString *signInText = [NSString stringWithContentsOfFile:signInConfig
                                                     encoding:NSUTF8StringEncoding error:nil] ?: @"";
    NSArray<NSString *> *section = GDTRcloneConfigSectionLines(signInText, @"signin");
    BOOL hasToken = NO;
    for (NSString *line in section) {
        if ([GDTRcloneConfigLineKey(line) isEqualToString:@"token"] &&
            [line rangeOfString:@"refresh_token"].location != NSNotFound) {
            hasToken = YES;
        }
    }
    if ([readable[@"status"] integerValue] != 0 || !hasToken) {
        return finish(1, @"verifyFailed");
    }

    // A running backup could write its old token back next to the new client.
    int lock = GDTTakeBackupLock(self.backupLockPath);
    if (lock == -1) {
        return finish(75, @"backupRunning");
    }
    NSString *reason = @"connected";
    NSFileManager *fileManager = NSFileManager.defaultManager;
    NSString *configDirectory = configPath.stringByDeletingLastPathComponent;
    if (![fileManager fileExistsAtPath:configDirectory] &&
        ![fileManager createDirectoryAtPath:configDirectory withIntermediateDirectories:YES
                                 attributes:@{NSFilePosixPermissions: @0700} error:nil]) {
        reason = @"updateFailed";
    } else if (GDTRcloneConfigIsEncrypted(configPath)) {
        reason = @"configEncrypted";
    } else {
        NSString *current = @"";
        if ([fileManager fileExistsAtPath:configPath]) {
            current = [NSString stringWithContentsOfFile:configPath encoding:NSUTF8StringEncoding error:nil];
        }
        NSString *updated = current
            ? GDTRcloneConfigReplacingSection(current, remote, section) : nil;
        if (!updated || !GDTWriteFileAtomicallyPrivate(
                [updated dataUsingEncoding:NSUTF8StringEncoding], configPath)) {
            reason = @"updateFailed";
        }
    }
    GDTReleaseBackupLock(lock);
    return finish([reason isEqualToString:@"connected"] ? 0 : 1, reason);
}

- (instancetype)init {
    self = [super init];
    if (self) {
        _fileManager = NSFileManager.defaultManager;
    }
    return self;
}

+ (instancetype)productionChecker {
    return [self productionCheckerWithCommandTimeoutForTesting:20.0];
}

+ (instancetype)productionCheckerWithCommandTimeoutForTesting:
    (NSTimeInterval)commandTimeout {
    GDTSetupHealthChecker *checker = [[self alloc] init];
    checker.commandAvailability = ^BOOL(NSString *command) {
        return GDTExecutablePath(command).length > 0;
    };
    checker.commandRunner = ^NSDictionary<NSString *, id> *(NSString *command,
                                                             NSArray<NSString *> *arguments) {
        return GDTRunSetupCommand(command, arguments, commandTimeout, NO);
    };
    checker.rcloneSourceProvider = ^NSString *{
        NSString *path = GDTExecutablePath(@"rclone");
        if (!path.length) return nil;
        if ([path hasPrefix:@"/usr/local/libexec/gdrive-tiger-backup/"]) return @"bundled";
        if ([path hasPrefix:@"/opt/homebrew/"] || [path hasPrefix:@"/usr/local/bin/"]) return @"homebrew";
        return @"other";
    };
    checker.interactiveCommandRunner = ^NSDictionary<NSString *, id> *(NSString *command,
                                                                        NSArray<NSString *> *arguments) {
        return GDTRunSetupCommand(command, arguments, GDTInteractiveTimeout, YES);
    };
    return checker;
}

- (NSDictionary<NSString *, id> *)snapshotForConfig:(NSDictionary<NSString *, NSString *> *)config {
    // flock is optional: without it the engine takes the same lock via perl.
    NSArray<NSString *> *requiredCommands = @[@"rclone", @"jq"];
    NSMutableArray<NSString *> *missingCommands = [NSMutableArray array];
    for (NSString *command in requiredCommands) {
        if (!self.commandAvailability || !self.commandAvailability(command)) {
            [missingCommands addObject:command];
        }
    }

    NSMutableDictionary<NSString *, id> *readyDetails = [NSMutableDictionary dictionary];
    NSString *rcloneSource = self.rcloneSourceProvider ? self.rcloneSourceProvider() : nil;
    if ([@[@"homebrew", @"bundled", @"other"] containsObject:rcloneSource ?: @""]) {
        readyDetails[@"rcloneSource"] = rcloneSource;
    }
    NSDictionary<NSString *, id> *dependencies = missingCommands.count
        ? GDTSetupRow(@"failure", @"setupCheckDependenciesMissing", @{@"missing": missingCommands})
        : GDTSetupRow(@"ready", @"setupCheckDependenciesReady", readyDetails);

    NSString *remoteName = GDTNormalizedRemote(config[@"RCLONE_REMOTE"]);
    NSDictionary<NSString *, id> *remote = nil;
    if (missingCommands.count || !self.commandRunner) {
        remote = GDTSetupRow(@"blocked", @"setupCheckRemoteBlocked", @{});
    } else {
        NSDictionary<NSString *, id> *listed = self.commandRunner(@"rclone", @[@"listremotes"]);
        NSString *configured = [listed[@"output"] isKindOfClass:NSString.class] ? listed[@"output"] : @"";
        NSString *expectedLine = [remoteName stringByAppendingString:@":"];
        BOOL found = NO;
        for (NSString *line in [configured componentsSeparatedByCharactersInSet:NSCharacterSet.newlineCharacterSet]) {
            if ([line isEqualToString:expectedLine]) {
                found = YES;
                break;
            }
        }

        if ([listed[@"status"] integerValue] != 0 || !found) {
            remote = GDTSetupRow(@"failure", @"setupCheckRemoteMissing",
                                 @{@"action": @"configureRemote"});
        } else {
            NSDictionary<NSString *, id> *access = self.commandRunner(
                @"rclone",
                @[@"about", expectedLine, @"--json"]
            );
            BOOL reachable = [access[@"status"] integerValue] == 0;
            // An empty client_id means rclone's shared Google client, which
            // Google is retiring. Unknown or unreadable config is not flagged.
            NSDictionary<NSString *, NSString *> *section = GDTRcloneConfigSection(
                self.commandRunner(@"rclone", @[@"config", @"show", remoteName]), remoteName);
            BOOL sharedClient = [section[@"type"] isEqualToString:@"drive"] &&
                !section[@"client_id"].length;
            if (sharedClient) {
                remote = reachable
                    ? GDTSetupRow(@"ready", @"setupCheckRemoteSharedClient",
                                  @{@"action": @"useOwnGoogleClient"})
                    : GDTSetupRow(@"failure", @"setupCheckRemoteSharedClientFailed",
                                  @{@"action": @"useOwnGoogleClient"});
            } else {
                remote = reachable
                    ? GDTSetupRow(@"ready", @"setupCheckRemoteReady", @{})
                    : GDTSetupRow(@"failure", @"setupCheckRemoteUnavailable",
                                  @{@"action": @"retryRemote"});
            }
        }
    }

    NSString *target = [config[@"GDRIVE_BACKUP_TARGET"] ?: @"apfs" lowercaseString];
    NSString *destinationPath = [target isEqualToString:@"nas"]
        ? config[@"GDRIVE_BACKUP_NAS_MOUNT"]
        : config[@"GDRIVE_BACKUP_VOLUME"];
    BOOL isDirectory = NO;
    BOOL exists = destinationPath.length &&
        [self.fileManager fileExistsAtPath:destinationPath isDirectory:&isDirectory];
    BOOL accessible = exists && isDirectory &&
        [self.fileManager isReadableFileAtPath:destinationPath] &&
        [self.fileManager isWritableFileAtPath:destinationPath];
    if ([target isEqualToString:@"nas"]) {
        accessible = accessible && self.commandRunner && GDTNetworkMountIsValid(
            self.commandRunner(@"mount", @[]), destinationPath
        );
    }
    NSDictionary<NSString *, id> *destination = accessible
        ? GDTSetupRow(@"ready", @"setupCheckDestinationReady", @{})
        : GDTSetupRow(@"failure", @"setupCheckDestinationUnavailable",
                      @{@"action": @"chooseDestination"});
    NSString *encryption = [config[@"GDRIVE_BACKUP_ENCRYPTION"] ?: @"none" lowercaseString];
    if ([encryption isEqualToString:@"apfs"]) {
        BOOL encryptedTargetReady = [target isEqualToString:@"apfs"] && accessible && self.commandRunner &&
            GDTEncryptedAPFSDestinationIsValid(
                self.commandRunner(@"diskutil", @[@"info", @"-plist", destinationPath]),
                destinationPath
            );
        if (!encryptedTargetReady) {
            destination = GDTSetupRow(@"failure", @"setupCheckEncryptedAPFSRequired",
                                      @{@"action": @"chooseDestination"});
        } else {
            destination = GDTSetupRow(@"ready", @"setupCheckEncryptedAPFSReady", @{});
        }
    } else if ([encryption isEqualToString:@"rclone-crypt"]) {
        NSString *cryptRemote = config[@"GDRIVE_BACKUP_CRYPT_REMOTE"] ?: @"";
        NSString *cryptDestination = destinationPath ?: @"";
        if ([target isEqualToString:@"nas"] && cryptDestination.length) {
            NSString *subdirectory = config[@"GDRIVE_BACKUP_NAS_SUBDIR"].length
                ? config[@"GDRIVE_BACKUP_NAS_SUBDIR"] : @"GoogleDrive-Backup";
            cryptDestination = [cryptDestination stringByAppendingPathComponent:subdirectory];
        }
        BOOL cryptReady = accessible && self.commandRunner &&
            GDTSetupRemoteNameIsSafe(cryptRemote) &&
            GDTRcloneCryptConfigIsValid(
                self.commandRunner(@"rclone", @[@"config", @"show", cryptRemote]),
                cryptRemote,
                cryptDestination
            );
        destination = cryptReady
            ? GDTSetupRow(@"ready", @"setupCheckRcloneCryptReady", @{})
            : GDTSetupRow(@"failure", @"setupCheckRcloneCryptInvalid",
                          @{@"action": @"configureEncryption"});
    }

    BOOL ready = [dependencies[@"status"] isEqualToString:@"ready"] &&
        [remote[@"status"] isEqualToString:@"ready"] &&
        [destination[@"status"] isEqualToString:@"ready"];
    return @{
        @"overall": ready ? @"ready" : @"failure",
        @"dependencies": dependencies,
        @"remote": remote,
        @"destination": destination
    };
}

@end
