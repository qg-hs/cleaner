//
//  LMLocalApp.m
//  CleanerUninstaller
//
//  
//  Copyright © 2018 Tencent. All rights reserved.
//

#import "LMLocalApp.h"
#import <QMCoreFunction/NSString+Extension.h>
#import <QMCoreFunction/NSFileManager+Extension.h>
#import <QMCoreFunction/NSArray+Extension.h>
#import <QMCoreFunction/McCoreFunction.h>
#import "LMPredefinedScaned.h"
#import "LMLocalAppListManager.h"
#import "LMSearchPath.h"
#import "PkgUninstallManager.h"
#import "LMUninstallXMLParseManager.h"
#import "LMASRecentProjectsXMLParse.h"
#import <libproc.h>
#import <signal.h>
#import <sys/stat.h>
#import <unistd.h>


static NSArray<NSDictionary *> *sLaunchPlistEntries = nil;
static NSTimeInterval sLaunchPlistCacheTime = 0;
static const NSTimeInterval kLaunchPlistCacheTTL = 10.0;

@implementation LMDateWrapper
- (instancetype)initWithDate:(NSDate *)date {
    self = [super init];
    if (self) {
        self.date = date;
    }
    return self;
}

@end


@interface LMLocalApp () {
    NSString *_bundleID;
    NSString *_appName;
    NSString *_showName;
    NSString *_executableName;
    NSString *_version;
    NSString *_buildVersion;
    NSNumber *_bundleSize;
    LMDateWrapper *_lastUsedDate;
    NSDictionary *_infoDict;

    NSNumber *_totalSize;

    NSMutableArray<LMFileGroup *> *_fileItemGroup;

    NSDate *_lastPostDate;
    LMPredefinedScaned *_predefinedScanner;

    PkgUninstallProvider *_pkgProvider;
    NSMutableArray<LMLocalApp *> *_otherSameBundleApps;

    NSArray<LMLoginItem *> *_loginItems;
}

@property(nonatomic, readonly, strong) NSDictionary *infoDict;

@end

@implementation LMLocalApp

+ (void)invalidateLaunchDaemonCache {
    @synchronized (self) {
        sLaunchPlistEntries = nil;
        sLaunchPlistCacheTime = 0;
    }
}

+ (NSArray<NSDictionary *> *)cachedLaunchPlistEntries {
    @synchronized (self) {
        NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
        if (sLaunchPlistEntries && (now - sLaunchPlistCacheTime) < kLaunchPlistCacheTTL) {
            return sLaunchPlistEntries;
        }

        NSMutableArray<NSDictionary *> *entries = [NSMutableArray array];
        NSFileManager *fileManager = [NSFileManager defaultManager];
        NSArray<NSString *> *daemonDirs = [LMSearchPath daemonPaths];

        for (NSString *dirPath in daemonDirs) {
            NSArray<NSString *> *subNames = [fileManager contentsOfDirectoryAtPath:dirPath error:NULL];
            for (NSString *subName in subNames) {
                if (![[subName pathExtension].lowercaseString isEqualToString:@"plist"]) {
                    continue;
                }
                NSString *fullPath = [dirPath stringByAppendingPathComponent:subName];
                NSDictionary *plistDict = [NSDictionary dictionaryWithContentsOfFile:fullPath];

                NSString *normalizedFileName = [[subName stringByReplacingOccurrencesOfString:@" " withString:@""] lowercaseString];
                NSString *label = @"";
                NSMutableArray<NSString *> *associatedBundleIDs = [NSMutableArray array];
                NSMutableArray<NSString *> *programPaths = [NSMutableArray array];

                if ([plistDict isKindOfClass:[NSDictionary class]]) {
                    id rawLabel = plistDict[@"Label"];
                    if ([rawLabel isKindOfClass:[NSString class]]) {
                        label = [[((NSString *)rawLabel) stringByReplacingOccurrencesOfString:@" " withString:@""] lowercaseString];
                    }

                    id assoc = plistDict[@"AssociatedBundleIdentifiers"];
                    if ([assoc isKindOfClass:[NSString class]]) {
                        NSString *norm = [[((NSString *)assoc) stringByReplacingOccurrencesOfString:@" " withString:@""] lowercaseString];
                        if (norm.length > 0) {
                            [associatedBundleIDs addObject:norm];
                        }
                    } else if ([assoc isKindOfClass:[NSArray class]]) {
                        for (id item in (NSArray *)assoc) {
                            if ([item isKindOfClass:[NSString class]]) {
                                NSString *norm = [[((NSString *)item) stringByReplacingOccurrencesOfString:@" " withString:@""] lowercaseString];
                                if (norm.length > 0) {
                                    [associatedBundleIDs addObject:norm];
                                }
                            }
                        }
                    }

                    id program = plistDict[@"Program"];
                    if ([program isKindOfClass:[NSString class]] && [((NSString *)program) hasPrefix:@"/"]) {
                        [programPaths addObject:program];
                    }
                    id programArgs = plistDict[@"ProgramArguments"];
                    if ([programArgs isKindOfClass:[NSArray class]]) {
                        for (id arg in (NSArray *)programArgs) {
                            if ([arg isKindOfClass:[NSString class]] && [((NSString *)arg) hasPrefix:@"/"]) {
                                [programPaths addObject:arg];
                            }
                        }
                    } else if ([programArgs isKindOfClass:[NSString class]] && [((NSString *)programArgs) hasPrefix:@"/"]) {
                        [programPaths addObject:programArgs];
                    }
                }

                [entries addObject:@{
                    @"path": fullPath,
                    @"fileName": normalizedFileName ?: @"",
                    @"label": label ?: @"",
                    @"associatedBundleIDs": associatedBundleIDs,
                    @"programPaths": programPaths
                }];
            }
        }

        sLaunchPlistEntries = [entries copy];
        sLaunchPlistCacheTime = now;
        return sLaunchPlistEntries;
    }
}

- (instancetype)initWithPath:(NSString *)bundlePath {
    self = [super init];
    if (self) {
        _bundlePath = bundlePath;
        _isScanComplete = NO;

#ifdef  DebugAppUninstallScanBySerial
        NSString *bundleID = self.bundleID;
        NSString *appName = self.appName;
        NSString *version = self.version;
        NSDate *lastUsedDate = self.lastUsedDate;
        NSLog(@"init local app, app bundleID is %@, appName is %@,version is%@, lastUsedDate is%@", bundleID, appName, version, lastUsedDate);
#endif

#ifndef DebugNotUseBrewStrategy
        _predefinedScanner = [[LMPredefinedScaned alloc] init];
#endif

        // _pkgProvider 在 scanFileItems 中延迟解析（确保 PkgUninstallManager searchAllPkgList 已完成）
        _pkgProvider = [[PkgUninstallManager shared] getProviderWithAppBundleId:self.bundleID];
    }
    return self;
}


- (void)setAllSystemLoginItems:(NSArray<LMLoginItem *> *)loginItem {
    self->_loginItems = loginItem;
}

- (NSArray<LMFileGroup *> *)fileItemGroup {
    @synchronized (self) {
        return [_fileItemGroup copy];
    }
}

- (NSArray<LMLocalApp *> *)otherSameBundleApps {
    @synchronized (self) {
        return [_otherSameBundleApps copy];
    }
}

- (NSString *)getNameWithBundleId {
    NSString *returnStr = @"";
    if (_appName) {
        returnStr = [returnStr stringByAppendingString:_appName];
    }
    
    returnStr = [returnStr stringByAppendingString:@"#"];
    if (_bundleID) {
        returnStr = [returnStr stringByAppendingString:_bundleID];
    }
    return returnStr;
}


- (NSArray<LMFileGroup *> *)validFileItemGroup {
    NSArray<LMFileGroup *> *groups = self.fileItemGroup;
    NSMutableArray *ret = [[NSMutableArray alloc] init];
    for (NSUInteger i = 0; i < [groups count]; i++) {
        if ([groups[i].filePaths count] > 0) {
            [ret addObject:groups[i]];
        }
    }
    return [ret copy];
}

- (NSDictionary *)infoDict {
    if (!_infoDict) {
        NSDictionary *dict = nil;
        NSString *infoPath = [_bundlePath stringByAppendingString:@"/Contents/Info.plist"];
        if ([[NSFileManager defaultManager] fileExistsAtPath:infoPath]) {
            dict = [[NSDictionary alloc] initWithContentsOfFile:infoPath];
        }
        if (!dict) {
            NSBundle *bundle = [NSBundle bundleWithPath:_bundlePath];
            dict = [bundle infoDictionary];
        }

        if (!dict) {
            return nil;
        }
        _infoDict = dict;
    }
    return _infoDict;
}

- (NSString *)bundleID {
    if (!_bundleID) {
        _bundleID = self.infoDict[(NSString *) kCFBundleIdentifierKey];
        if (![_bundleID isKindOfClass:[NSString class]] || [_bundleID length] == 0) {
            _bundleID = nil;
            return nil;
        }
    }
    return _bundleID;
}

- (NSString *)appName {
    if (!_appName) {
        NSString *appNameString = self.infoDict[(NSString *) kCFBundleNameKey];
        if (![appNameString isKindOfClass:[NSString class]] || [appNameString length] == 0) {
            appNameString = [[_bundlePath lastPathComponent] stringByDeletingPathExtension];
            if ([appNameString length] == 0) {
                return nil;
            }
        }
        _appName = appNameString;
    }
    return _appName;
}

- (NSString *)showName {
    if (!_showName) {
        NSBundle *bundle = [NSBundle bundleWithPath:_bundlePath];
        NSString *displayName = [bundle localizedInfoDictionary][@"CFBundleDisplayName"];
        if (![displayName isKindOfClass:[NSString class]] || displayName.length == 0) {
            displayName = [[_bundlePath lastPathComponent] stringByDeletingPathExtension];
            if (displayName.length == 0) {
                displayName = self.appName;
            }
        }
        _showName = displayName;
    }
    return _showName;
}

- (NSString *)executableName {
    if (!_executableName) {
        NSBundle *bundle = [NSBundle bundleWithPath:_bundlePath];
        NSString *executableNameString = self.infoDict[(NSString *) kCFBundleExecutableKey];
        if (![executableNameString isKindOfClass:[NSString class]] || [executableNameString length] == 0) {
            executableNameString = [[bundle executablePath] lastPathComponent];
            if ([executableNameString length] == 0) {
                executableNameString = self.appName;
            }
        }
        _executableName = executableNameString;
    }
    return _executableName;
}

- (NSString *)version {
    if (!_version) {
        NSString *shortVersion = nil;
        NSString *shortVersionStr = self.infoDict[@"CFBundleShortVersionString"];
        if ([shortVersionStr isKindOfClass:[NSString class]] && shortVersionStr.length > 0)
            shortVersion = [shortVersionStr versionString];

        NSString *bundleVersion = nil;
        NSString *bundleVersionStr = self.infoDict[(NSString *) kCFBundleVersionKey];
        if ([bundleVersionStr isKindOfClass:[NSString class]] && bundleVersionStr.length > 0)
            bundleVersion = [bundleVersionStr versionString];

        if (!shortVersion && !bundleVersion)
            _version = @"0.0";
        else if (!shortVersion)
            _version = bundleVersion;
        else if (!bundleVersion)
            _version = shortVersion;
        else if ([shortVersion isEqualToString:bundleVersion])
            _version = shortVersion;
        else if ([shortVersion hasPrefix:bundleVersion] || [shortVersion hasSuffix:bundleVersion])
            _version = shortVersion;
        else if ([bundleVersion hasPrefix:shortVersion] || [bundleVersion hasSuffix:shortVersion])
            _version = bundleVersion;
        else {
            NSArray *shortItems = [shortVersion componentsSeparatedByString:@"."];
            NSArray *bundleItems = [bundleVersion componentsSeparatedByString:@"."];

            BOOL numberSame = YES;
            for (NSUInteger i = 0; i < shortItems.count && i < bundleItems.count; i++) {
                if ([shortItems[i] intValue] != [bundleItems[i] intValue]) {
                    numberSame = NO;
                    break;
                }
            }

            if (numberSame)
                _version = shortItems.count > bundleItems.count ? shortVersion : bundleVersion;
            else
                _version = shortVersion;
        }
    }
    return _version;
}

- (NSNumber *)bundleSize {
    if (!_bundleSize) {
        MDItemRef item = MDItemCreate(kCFAllocatorDefault, (__bridge CFStringRef) _bundlePath);
        if (item) {
            NSNumber *size = (__bridge_transfer NSNumber *) MDItemCopyAttribute(item, kMDItemFSSize);
            if (size && [size isKindOfClass:[NSNumber class]]) {
                _bundleSize = size;
            }
            CFRelease(item);
        } else {
            NSDictionary *attributes = [[NSFileManager defaultManager] attributesOfItemAtPath:_bundlePath error:NULL];
            NSNumber *size = attributes[NSFileSize];
            if (size && [size isKindOfClass:[NSNumber class]]) {
                _bundleSize = size;
            }
        }

        if (!_bundleSize || [_bundleSize unsignedLongLongValue] == 0) {
            uint64 fileSize = [[NSFileManager defaultManager] diskSizeAtPath:_bundlePath];
            _bundleSize = @(fileSize);
        }
    }
    return _bundleSize;
}

- (NSDate *)lastUsedDate {
    if (!_lastUsedDate) {
        _lastUsedDate = [[LMDateWrapper alloc] init];
        MDItemRef item = MDItemCreate(kCFAllocatorDefault, (__bridge CFStringRef) _bundlePath);
        if (item) {
            NSDate *lastUsedData = (__bridge_transfer NSDate *) MDItemCopyAttribute(item, kMDItemLastUsedDate);
            if (lastUsedData && [lastUsedData isKindOfClass:[NSDate class]]) {
                _lastUsedDate.date = lastUsedData;
            }
            CFRelease(item);
        };
    }
    return _lastUsedDate.date;
}

- (NSInteger)totalSize {
    NSArray *groupArray = self.fileItemGroup;
    NSInteger ret = 0;
    for (LMFileGroup *group in groupArray) {
        ret = ret + group.totalSize;
    }
    _totalSize = [[NSNumber alloc] initWithLong:ret];
    return [_totalSize longValue];
}

- (NSImage *)icon {
    NSImage *_icon = nil;
    @try {
        NSImage *iconImage = [[NSWorkspace sharedWorkspace] iconForFile:_bundlePath];
        if (iconImage != nil) {
            [iconImage setSize:NSMakeSize(32, 32)];
            _icon = iconImage;
        }
    }
    @catch (NSException *exception) {
        _icon = nil;
    }

    if (!_icon) {
        static NSImage *defaultIcon = nil;
        static dispatch_once_t onceToken;
        dispatch_once(&onceToken, ^{
            defaultIcon = [[NSWorkspace sharedWorkspace] iconForFileType:NSFileTypeForHFSTypeCode(kGenericApplicationIcon)];
            [defaultIcon setSize:NSMakeSize(32, 32)];
        });
        _icon = defaultIcon;
    }
    return _icon;
}

- (NSInteger)fileItemCount {
    NSInteger count = 0;
    NSArray<LMFileGroup *> *groupArray = self.fileItemGroup;
    for (LMFileGroup *group in groupArray) {
        count += [group.filePaths count];
    }
    return count;
}

- (BOOL)isBundleItemDelected {
    LMFileGroup *bundleGroup = [self groupByType:LMFileTypeBundle];
    return [bundleGroup.filePaths count] == 0;
}

- (NSInteger)selectedCount {
    NSInteger count = 0;
    for (LMFileGroup *group in self.fileItemGroup) {
        count += group.selectedCount;
    }
    return count;
}


- (NSInteger)selectedSize {
    NSInteger size = 0;
    for (LMFileGroup *group in self.fileItemGroup) {
        size += group.selectedSize;
    }
    return size;
}

#pragma mark - Process Detection & Termination

- (NSArray<NSNumber *> *)runningPIDsForSelectedBundles {
    NSMutableSet<NSNumber *> *pids = [NSMutableSet set];
    pid_t selfPid = getpid();

    NSMutableArray<NSString *> *selectedBundlePaths = [NSMutableArray array];
    LMFileGroup *bundleGroup = [self groupByType:LMFileTypeBundle];
    for (LMFileItem *item in bundleGroup.filePaths) {
        if (item.isSelected && item.path.length > 0) {
            NSString *cleanPath = item.path;
            while (cleanPath.length > 1 && [cleanPath hasSuffix:@"/"]) {
                cleanPath = [cleanPath substringToIndex:cleanPath.length - 1];
            }
            [selectedBundlePaths addObject:cleanPath];
        }
    }

    // 兼容 VMware 仅勾选虚拟机文件的场景
    BOOL matchByBundleIDOnly = NO;
    if (selectedBundlePaths.count == 0 && [self.bundleID isEqualToString:@"com.vmware.fusion"]) {
        LMFileGroup *otherGroup = [self groupByType:LMFileTypeOther];
        for (LMFileItem *item in otherGroup.filePaths) {
            if (item.isSelected) {
                matchByBundleIDOnly = YES;
                break;
            }
        }
    }

    if (selectedBundlePaths.count == 0 && !matchByBundleIDOnly) {
        return @[];
    }

    // 1. 通过 NSRunningApplication 匹配主应用进程
    if (self.bundleID.length > 0) {
        NSArray<NSRunningApplication *> *runningApps = [NSRunningApplication runningApplicationsWithBundleIdentifier:self.bundleID];
        for (NSRunningApplication *app in runningApps) {
            pid_t pid = app.processIdentifier;
            if (pid <= 1 || pid == selfPid) {
                continue;
            }
            if (matchByBundleIDOnly) {
                [pids addObject:@(pid)];
                continue;
            }
            NSString *appPath = app.bundleURL.path;
            for (NSString *selectedPath in selectedBundlePaths) {
                if ([appPath isEqualToString:selectedPath] || [selectedPath isParentPath:appPath]) {
                    [pids addObject:@(pid)];
                    break;
                }
            }
        }
    }

    // 2. 通过 proc_listallpids + proc_pidpath 匹配 .app 内部所有子进程（Electron Helper/GPU/Renderer/ShipIt 等）
    if (selectedBundlePaths.count > 0) {
        int bufSize = proc_listallpids(NULL, 0);
        if (bufSize > 0) {
            int pidCount = bufSize + 64;
            pid_t *pidList = (pid_t *)calloc((size_t)pidCount, sizeof(pid_t));
            if (pidList) {
                int actualCount = proc_listallpids(pidList, (int)(pidCount * (int)sizeof(pid_t)));
                char pathBuf[PROC_PIDPATHINFO_MAXSIZE];
                for (int i = 0; i < actualCount; i++) {
                    pid_t pid = pidList[i];
                    if (pid <= 1 || pid == selfPid) {
                        continue;
                    }
                    int len = proc_pidpath(pid, pathBuf, sizeof(pathBuf));
                    if (len <= 0) {
                        continue;
                    }
                    NSString *procPath = [[NSString alloc] initWithBytes:pathBuf length:(NSUInteger)len encoding:NSUTF8StringEncoding];
                    if (procPath.length == 0) {
                        continue;
                    }
                    for (NSString *selectedPath in selectedBundlePaths) {
                        NSString *prefix = [selectedPath stringByAppendingString:@"/"];
                        if ([procPath hasPrefix:prefix] || [procPath isEqualToString:selectedPath]) {
                            [pids addObject:@(pid)];
                            break;
                        }
                    }
                }
                free(pidList);
            }
        }
    }

    return [pids allObjects];
}

- (BOOL)hasRunningProcessesForSelectedBundles {
    return [self runningPIDsForSelectedBundles].count > 0;
}

- (void)terminateRunningProcessesForSelectedBundles {
    NSArray<NSNumber *> *targetPids = [self runningPIDsForSelectedBundles];
    if (targetPids.count == 0) {
        return;
    }

    NSLog(@"%s terminating %lu processes for %@: %@", __FUNCTION__, (unsigned long)targetPids.count, self.showName, targetPids);

    // 1. 优先优雅退出（SIGTERM / terminate）
    for (NSNumber *pidNum in targetPids) {
        pid_t pid = [pidNum intValue];
        NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
        if (app) {
            [app terminate];
        } else {
            kill(pid, SIGTERM);
        }
    }

    // 短暂等待退出（最多 250ms）
    for (int i = 0; i < 5; i++) {
        BOOL anyAlive = NO;
        for (NSNumber *pidNum in targetPids) {
            if (kill([pidNum intValue], 0) == 0) {
                anyAlive = YES;
                break;
            }
        }
        if (!anyAlive) {
            return;
        }
        usleep(50 * 1000);
    }

    // 2. 仍未退出则强制终止（SIGKILL / forceTerminate + root 兜底）
    for (NSNumber *pidNum in targetPids) {
        pid_t pid = [pidNum intValue];
        if (kill(pid, 0) != 0) {
            continue;
        }
        NSRunningApplication *app = [NSRunningApplication runningApplicationWithProcessIdentifier:pid];
        if (app) {
            [app forceTerminate];
        }
        if (kill(pid, 0) == 0) {
            kill(pid, SIGKILL);
        }
        if (kill(pid, 0) == 0) {
            [[McCoreFunction shareCoreFuction] killProcessByID:pid];
        }
    }

    // 等待内核回收文件句柄（最多 300ms）
    for (int i = 0; i < 6; i++) {
        BOOL anyAlive = NO;
        for (NSNumber *pidNum in targetPids) {
            if (kill([pidNum intValue], 0) == 0) {
                anyAlive = YES;
                break;
            }
        }
        if (!anyAlive) {
            break;
        }
        usleep(50 * 1000);
    }
}

static NSInteger deletionPriorityForFileType(LMFileType type) {
    switch (type) {
        case LMFileTypeSignal:
            return 0;
        case LMFileTypeDaemon:
            return 1; // 优先卸载 LaunchAgents/LaunchDaemons，防止 KeepAlive 进程复活回写文件
        case LMFileTypeLoginItem:
            return 2;
        case LMFileTypeKextWithPath:
        case LMFileTypeKextWithBundleId:
            return 3;
        case LMFileTypeBundle:
            return 4;
        case LMFileTypeFileSystem:
        case LMFileTypePreferencePane:
            return 5;
        default:
            return 6;
    }
}

- (void)delSelectedItem {
    NSArray<LMFileGroup *> *groupsSnapshot = self.fileItemGroup;
    NSInteger progressMax = [self selectedCount] + [groupsSnapshot count];
    if (progressMax <= 0) {
        progressMax = 1;
    }
    NSLog(@"%s, coutToDel:%ld", __FUNCTION__, (long)progressMax);
    dispatch_async(dispatch_get_global_queue(0, 0), ^{
        __block NSInteger progressCount = 0;
        self->_lastPostDate = [NSDate date];

        // 1. 删除前先彻底终止关联进程及子进程，防止运行中进程回写偏好/缓存文件
        [self terminateRunningProcessesForSelectedBundles];

        // 2. 按依赖安全顺序排序执行删除（Daemon/LoginItem/Kext -> Bundle -> 残留数据）
        NSArray<LMFileGroup *> *orderedGroups = [groupsSnapshot sortedArrayUsingComparator:^NSComparisonResult(LMFileGroup *g1, LMFileGroup *g2) {
            NSInteger p1 = deletionPriorityForFileType(g1.fileType);
            NSInteger p2 = deletionPriorityForFileType(g2.fileType);
            if (p1 < p2) return NSOrderedAscending;
            if (p1 > p2) return NSOrderedDescending;
            return NSOrderedSame;
        }];

        NSMutableArray<LMFileItem *> *deleteBundleItems = [NSMutableArray array];
        NSInteger totalBundleCount = 0;

        for (LMFileGroup *group in orderedGroups) {
            [self postDeletedProgressNotification:progressCount++ progressMax:progressMax isFinished:NO];
            
            if (group.fileType == LMFileTypeBundle) {
                totalBundleCount = group.filePaths.count;
            }
            
            [group delSelectedItem:^(LMFileItem *_Nonnull delectedItem) {
                if (delectedItem.isDeleted && delectedItem.type == LMFileTypeBundle) {
                    [deleteBundleItems addObject:delectedItem];
                }

                // 发送清理进度
                [self postDeletedProgressNotification:progressCount++ progressMax:progressMax isFinished:NO];
            }];
        }

        [self clearLeaveOverThingsAfterBundleRemove:deleteBundleItems withBundleCount:totalBundleCount];
        [LMLocalApp invalidateLaunchDaemonCache];

        [self postDeletedProgressNotification:progressMax progressMax:progressMax isFinished:YES];
    });
}


// 当app完全卸载完成时, 删除一些额外信息, 包括 dock 栏, pkgInfo 等
- (void)clearLeaveOverThingsAfterBundleRemove:(NSArray<LMFileItem *> *)removedBundleItems  withBundleCount:(NSInteger) totalBundleCount {

    if (removedBundleItems.count < 1 || totalBundleCount < 1) {
        return;
    }

    // 移除 Dock 栏上固定图标
    for (LMFileItem *removedBundleItem in removedBundleItems) {
        [self removeIconFromDock:removedBundleItem];
    }

    BOOL allBundleRemoved = removedBundleItems.count == totalBundleCount;
    if (allBundleRemoved) {
        [_pkgProvider removePkgInfo];
    }
}

- (void)cleanDeletedItems {
    for (LMFileGroup *group in self.fileItemGroup) {
        [group cleanDeletedItem];
    }
}


- (void)postDeletedProgressNotification:(NSInteger)progressCount progressMax:(NSInteger)max isFinished:(BOOL)isFinished {
    float progress = (float) progressCount / max;

    while (_lastPostDate && [_lastPostDate timeIntervalSinceNow] > -0.02) {
        usleep(1000 * 20);
    }
    dispatch_async(dispatch_get_main_queue(), ^{
        NSDictionary *userInfo = @{
                LMNotificationKeyDelProgress: @(progress),
                LMNotificationKeyIsDelFinished: @(isFinished)
        };
        [[NSNotificationCenter defaultCenter] postNotificationName:LMNotificationDelectProgress object:self userInfo:userInfo];
    });
    _lastPostDate = [NSDate date];
}


// 删除Dock中的Icon图标 =>只删除常驻类型的
- (void)removeIconFromDock:(LMFileItem *)fileItem {
    CFPreferencesAppSynchronize(CFSTR("com.apple.dock"));
    id apps = (__bridge_transfer NSArray *) CFPreferencesCopyAppValue(CFSTR("persistent-apps"), CFSTR("com.apple.dock"));

    if (!apps || ![apps isKindOfClass:[NSArray class]])
        return;

    NSMutableArray *removeApps = [[NSMutableArray alloc] init];
    for (id appInfo in apps) {
        if (![appInfo isKindOfClass:[NSDictionary class]])
            continue;
        NSDictionary *titleInfo = [appInfo objectForKey:@"tile-data"];
        if (!titleInfo || ![titleInfo isKindOfClass:[NSDictionary class]])
            continue;
        NSDictionary *fileInfo = [titleInfo objectForKey:@"file-data"];
        if (!fileInfo || ![fileInfo isKindOfClass:[NSDictionary class]])
            continue;

        NSString *fileURLString = [fileInfo objectForKey:@"_CFURLString"];
        NSURL *fileURL = [NSURL URLWithString:fileURLString];
        NSString *filePath = [fileURL path];
        if (!filePath)
            continue;

        NSString *dockName = [[filePath.lastPathComponent stringByDeletingPathExtension] lowercaseString];

        if ([filePath hasPrefix:fileItem.path]) {
            [removeApps addObject:appInfo];
        } else if ([[fileItem.path stringByAbbreviatingWithTildeInPath] hasPrefix:@"~/.Trash"]
                && ![[NSFileManager defaultManager] fileExistsAtPath:filePath]
                && ([[self.appName lowercaseString] hasPrefix:dockName] ||
                [[self.executableName lowercaseString] hasPrefix:dockName] ||
                [dockName hasPrefix:[self.appName lowercaseString]] ||
                [dockName hasPrefix:[self.executableName lowercaseString]] ||
                [[fileItem.path.lastPathComponent lowercaseString] hasPrefix:dockName])) {
            [removeApps addObject:appInfo];
        }
    }

    if ([removeApps count] > 0) {
        apps = [apps arrayByRemoveObjectsFromArray:removeApps];

        CFPreferencesSetAppValue(CFSTR("persistent-apps"), (__bridge CFArrayRef) apps, CFSTR("com.apple.dock"));
        CFPreferencesAppSynchronize(CFSTR("com.apple.dock"));

        system("killall Dock");
    }
}


- (NSString *)description {
    return [NSString stringWithFormat:@"bundleId:%@\n isScanComplete:%hhd\n, appName:%@\n, showName:%@\n, version:%@\n, bundlePath:%@\n, lastUsedDate:%@\n, totalSize:%ld, icon:%p, fileItems:%@, ", self.bundleID, self.isScanComplete, self.appName, self.showName, self.version, self.bundlePath, self.lastUsedDate, (long)self.totalSize, self.icon, self.fileItemGroup];
}

- (void)removeDup:(NSMutableArray<LMFileGroup *> *)fileItemGroup {
    int groupCount = (int) [fileItemGroup count];
    for (int i = groupCount - 1; i >= 0; i--) {
        NSMutableArray *searchArray = [fileItemGroup[i].filePaths mutableCopy];
        NSMutableArray *resultArray = [NSMutableArray array];

        for (LMFileItem *itemPath in searchArray) {
            BOOL exists = NO;
            for (int j = groupCount - 1; j >= 0; j--) {
                if (j == i) continue;

                if (filepathExistsAtGroup(itemPath, fileItemGroup[j])) {
                    exists = YES;
                    break;
                }
            }
            if (!exists) {
                [resultArray addObject:itemPath];
            }
        }
        fileItemGroup[i].filePaths = [resultArray copy];
    }

    // 如果去重时删除了主Bundle
    LMFileGroup *bundleGroup = [self groupByType:LMFileTypeBundle inGroups:fileItemGroup];
    if ([bundleGroup.filePaths count] == 0) {
        [bundleGroup addFileItem:[LMFileItem itemWithPath:_bundlePath withType:LMFileTypeBundle]];
    }
}

- (void)scanFileItems:(AppScanType)scanType {
    LMLocalAppListManager *manager = [LMLocalAppListManager defaultManager];

    NSMutableArray<LMFileGroup *> *fileItemGroups = [[NSMutableArray alloc] init];
    // 用 brew 的搜索逻辑进行搜索
    [_predefinedScanner setScanApp:[self.appName stringByAppendingPathExtension:@"app"]];
    if (scanType == AppUninstall && manager.stopScaning) {
        return;
    }

    // 延迟解析 _pkgProvider，确保 PkgUninstallManager searchAllPkgList 完成后可动态命中
    if (!_pkgProvider && self.bundleID.length > 0) {
        _pkgProvider = [[PkgUninstallManager shared] getProviderWithAppBundleId:self.bundleID];
    }
    // 使用 pkgutil 的搜索逻辑进行搜索
    [_pkgProvider searchAllItems];
    if (scanType == AppUninstall && manager.stopScaning) {
        return;
    }

    [fileItemGroups addObject:[self searchBundles]];
    [fileItemGroups addObject:[self searchKext]];
    [fileItemGroups addObject:[self searchFileSystem]];
    [fileItemGroups addObject:[self searchPreferencePane]];
    [fileItemGroups addObject:[self searchLoginItem]];

    if (scanType == AppUninstall && manager.stopScaning) {
        return;
    }

    [fileItemGroups addObject:[self searchSupports]];
    if (scanType == AppUninstall && manager.stopScaning) {
        return;
    }
    [fileItemGroups addObject:[self searchCaches]];
    [fileItemGroups addObject:[self searchPreferences]];
    if (scanType == AppUninstall && manager.stopScaning) {
        return;
    }
    [fileItemGroups addObject:[self searchStates]];

    [fileItemGroups addObject:[self searchCrashReporters]];
    [fileItemGroups addObject:[self searchLogs]];
    [fileItemGroups addObject:[self searchSandboxs]];
    [fileItemGroups addObject:[self searchLaunchDaemons:fileItemGroups]];

    [fileItemGroups addObject:[self searchOthers]];

    // 去除重复或包含的路径(采用倒序的原因是如果出现重复尽量保留前面扫描的路径)
    [self removeDup:fileItemGroups];

    if (scanType == AppUninstall && manager.stopScaning) {
        return;
    }

    @synchronized (self) {
        _totalSize = nil;
        _fileItemGroup = fileItemGroups;
    }
    _isScanComplete = YES;
}

- (void)sendDebugInnerScanNotification:(NSString *)phraseName {
#ifdef  DebugAppUninstallScanBySerial
    NSMutableDictionary *info = [NSMutableDictionary dictionary];
    [info setObject:self forKey:LMKeyScanProgressCurObject];
    [info setObject:[NSString stringWithFormat:@"search:%@", phraseName] forKey:LMKeyScanProgressCurPhrase];
    
    dispatch_async(dispatch_get_main_queue(), ^{
        [[NSNotificationCenter defaultCenter] postNotificationName:LMNotificationScanInnerProgress
                                                            object:self
                                                          userInfo:info];
    });
    
    [NSThread sleepForTimeInterval:3.0];
#endif
}


- (LMFileGroup *)groupByType:(LMFileType)type inGroups:(NSMutableArray *)groups {
    for (LMFileGroup *group in groups) {
        if (group.fileType == type) {
            return group;
        }
    }
    return nil;
}

- (LMFileGroup *)groupByType:(LMFileType)type {
    for (LMFileGroup *group in self.fileItemGroup) {
        if (group.fileType == type) {
            return group;
        }
    }
    return nil;
}

- (LMFileGroup *)searchBundles {
    [self sendDebugInnerScanNotification:[LMFileItem getLMFileTypeName:LMFileTypeBundle]];

    LMFileGroup *applicationItem = [self searchApplication];
    NSArray<LMLocalApp *> *others = self.otherSameBundleApps;
    if (others.count > 0) {
        for (LMLocalApp *otherApp in others) {
            LMFileGroup *otherApplicationItem = [otherApp searchApplication];
            [applicationItem merge:otherApplicationItem];
        }
    }

    NSArray *pkgSearchBundlePaths = [_pkgProvider searchBundles];
    LMFileGroup *pkgSearchGroup = [[LMFileGroup alloc] init];
    pkgSearchGroup.fileType = LMFileTypeBundle;
    pkgSearchGroup.filePaths = [self genFileItemArrayWithPaths:pkgSearchBundlePaths withType:LMFileTypeBundle];

    [applicationItem merge:pkgSearchGroup];

    return applicationItem;
}

- (LMFileGroup *)searchApplication {
    LMFileGroup *group = [[LMFileGroup alloc] init];
    group.fileType = LMFileTypeBundle;
    NSArray *pathArray = self.bundlePath ? @[self.bundlePath] : @[];
    group.filePaths = [self genFileItemArrayWithPaths:pathArray withType:LMFileTypeBundle];
    return group;
}

- (LMFileGroup *)searchKext {
    [self sendDebugInnerScanNotification:[LMFileItem getLMFileTypeName:LMFileTypeKextWithPath]];

    LMFileGroup *group = [[LMFileGroup alloc] init];

    NSArray *pkgKexts = [_pkgProvider scanKext];
    NSArray *predefineKexts = [_predefinedScanner scanKext];

    NSMutableArray *filePaths = [NSMutableArray array];
    if (pkgKexts && pkgKexts.count > 0) {
        group.fileType = LMFileTypeKextWithPath;
        [filePaths addObjectsFromArray:[self genFileItemArrayWithPaths:pkgKexts withType:LMFileTypeKextWithPath]];
    } else if (predefineKexts && predefineKexts.count > 0) {
        group.fileType = LMFileTypeKextWithBundleId;
        [filePaths addObjectsFromArray:[self genFileItemArrayWithPaths:predefineKexts withType:LMFileTypeKextWithBundleId]];
    }

    group.filePaths = filePaths;
    return group;
}

- (LMFileGroup *)searchFileSystem {
    [self sendDebugInnerScanNotification:[LMFileItem getLMFileTypeName:LMFileTypeFileSystem]];

    LMFileGroup *group = [[LMFileGroup alloc] init];
    group.fileType = LMFileTypeFileSystem;
    NSArray *searchPaths = [_pkgProvider searchFileSystem];

    NSMutableArray *filePaths = [NSMutableArray array];
    [filePaths addObjectsFromArray:[self genFileItemArrayWithPaths:searchPaths withType:LMFileTypeFileSystem]];
    group.filePaths = filePaths;

    return group;
}


- (LMFileGroup *)searchPreferencePane {
    [self sendDebugInnerScanNotification:[LMFileItem getLMFileTypeName:LMFileTypePreferencePane]];

    LMFileGroup *group = [[LMFileGroup alloc] init];
    group.fileType = LMFileTypePreferencePane;

    NSMutableSet<NSString *> *allSet = [NSMutableSet set];
    NSArray *pkgPaths = [_pkgProvider searchPreferencePane];
    if (pkgPaths.count > 0) {
        [allSet addObjectsFromArray:pkgPaths];
    }

    // 直接扫描 /Library/PreferencePanes 与 ~/Library/PreferencePanes，同时校验 .prefPane 内部 Info.plist BundleID
    NSArray<NSString *> *paneDirs = [LMSearchPath preferencePanePaths];
    NSMutableArray *matchedByName = [self searchFiles:paneDirs options:kMcSearchByName | kMcSearchByBundleID suffixRegex:nil fileGroup:group];
    [allSet addObjectsFromArray:matchedByName];

    NSMutableSet<NSString *> *names = [NSMutableSet set];
    NSMutableSet<NSString *> *shortNames = [NSMutableSet set];
    NSMutableSet<NSString *> *bundleIDs = [NSMutableSet set];
    NSMutableSet<NSString *> *companies = [NSMutableSet set];
    NSMutableSet<NSString *> *bundlePaths = [NSMutableSet set];
    [self collectMatchTokensForGroup:group outNames:names outShortNames:shortNames outBundleIDs:bundleIDs outCompanyNames:companies outBundlePaths:bundlePaths];

    NSFileManager *fm = [NSFileManager defaultManager];
    for (NSString *paneDir in paneDirs) {
        NSArray<NSString *> *items = [fm contentsOfDirectoryAtPath:paneDir error:NULL];
        for (NSString *itemName in items) {
            if (![[itemName pathExtension].lowercaseString isEqualToString:@"prefpane"]) {
                continue;
            }
            NSString *fullPath = [paneDir stringByAppendingPathComponent:itemName];
            NSString *infoPlist = [fullPath stringByAppendingPathComponent:@"Contents/Info.plist"];
            NSDictionary *dict = [NSDictionary dictionaryWithContentsOfFile:infoPlist];
            NSString *paneBundleId = [dict[(NSString *)kCFBundleIdentifierKey] isKindOfClass:[NSString class]] ? dict[(NSString *)kCFBundleIdentifierKey] : nil;
            NSString *normPaneBid = [[paneBundleId stringByReplacingOccurrencesOfString:@" " withString:@""] lowercaseString];
            if (normPaneBid.length == 0) {
                continue;
            }
            for (NSString *bid in bundleIDs) {
                if ([normPaneBid isEqualToString:bid]
                    || ([bid containsString:@"."] && [normPaneBid hasPrefix:[bid stringByAppendingString:@"."]])) {
                    [allSet addObject:fullPath];
                    break;
                }
            }
        }
    }

    NSMutableArray *filePaths = [NSMutableArray array];
    [filePaths addObjectsFromArray:[self genFileItemArrayWithPaths:[allSet allObjects] withType:LMFileTypePreferencePane]];
    filePaths = [self removeDupInArray:filePaths];
    group.filePaths = filePaths;

    return group;
}

- (LMFileGroup *)searchLoginItem {
    [self sendDebugInnerScanNotification:[LMFileItem getLMFileTypeName:LMFileTypeLoginItem]];

    LMFileGroup *group = [[LMFileGroup alloc] init];
    group.fileType = LMFileTypeLoginItem;
    NSMutableArray *filePaths = [NSMutableArray array];
    NSMutableSet<NSString *> *seenNames = [NSMutableSet set];

    for (LMLocalApp *app in [self allAppsIncludingMerged]) {
        if (app.bundlePath.length == 0) {
            continue;
        }
        LMLoginItem *loginItem = [LoginItemManager loginItemAt:app.bundlePath in:self->_loginItems];
        if (loginItem && loginItem.displayName.length > 0 && ![seenNames containsObject:loginItem.displayName]) {
            [seenNames addObject:loginItem.displayName];
            [filePaths addObjectsFromArray:[self genFileItemArrayWithPaths:@[loginItem.displayName] withType:LMFileTypeLoginItem]];
        }
    }

    group.filePaths = filePaths;
    return group;
}

- (LMFileGroup *)searchRunningApp {
    LMFileGroup *group = [[LMFileGroup alloc] init];
    group.fileType = LMFileTypeSignal;
    NSArray *predefineKillSignal = [_predefinedScanner scanSignal];
    NSMutableArray *filePaths = [NSMutableArray array];
    [filePaths addObjectsFromArray:[self genFileItemArrayWithPaths:predefineKillSignal withType:LMFileTypeSignal]];
    group.filePaths = filePaths;
    return group;
}

- (LMFileGroup *)searchSupports {
    [self sendDebugInnerScanNotification:[LMFileItem getLMFileTypeName:LMFileTypeSupport]];

    LMFileGroup *group = [[LMFileGroup alloc] init];
    group.fileType = LMFileTypeSupport;
    NSArray *searchPaths = [LMSearchPath supportPaths];

    NSMutableSet *allSets = [NSMutableSet set];
    NSMutableArray *searchArray = [self searchFiles:searchPaths options:kMcSearchByName | kMcSearchByBundleID | kMcSearchByCompany suffixRegex:nil fileGroup:group];
    [allSets addObjectsFromArray:searchArray];
    [allSets addObjectsFromArray:[_predefinedScanner scanSupports]];
    [allSets addObjectsFromArray:[_pkgProvider scanSupports]];

    NSMutableArray *filePaths = [NSMutableArray array];
    [filePaths addObjectsFromArray:[self genFileItemArrayWithPaths:[allSets allObjects] withType:LMFileTypeSupport]];
    filePaths = [self removeDupInArray:filePaths];
    group.filePaths = filePaths;

    return group;
}

- (LMFileGroup *)searchCaches {
    [self sendDebugInnerScanNotification:[LMFileItem getLMFileTypeName:LMFileTypeCache]];

    LMFileGroup *group = [[LMFileGroup alloc] init];
    group.fileType = LMFileTypeCache;

    NSArray *searchPaths = [LMSearchPath cachesPaths];
    NSMutableArray *result = [self searchFiles:searchPaths options:kMcSearchByName | kMcSearchByBundleID | kMcSearchByCompany suffixRegex:nil fileGroup:group];
    [result addObjectsFromArray:[_predefinedScanner scanCaches]];
    NSMutableArray *filePaths = [NSMutableArray array];
    [filePaths addObjectsFromArray:[self genFileItemArrayWithPaths:result withType:LMFileTypeCache]];
    filePaths = [self removeDupInArray:filePaths];
    group.filePaths = filePaths;
    return group;
}

- (LMFileGroup *)searchPreferences {
    [self sendDebugInnerScanNotification:[LMFileItem getLMFileTypeName:LMFileTypePreference]];

    LMFileGroup *group = [[LMFileGroup alloc] init];
    group.fileType = LMFileTypePreference;

    NSArray *searchPaths = [LMSearchPath preferencesPaths];
    NSMutableArray *result = [self searchFiles:searchPaths options:kMcSearchByBundleID | kMcSearchByName suffixRegex:nil fileGroup:group];

    [result addObjectsFromArray:[_predefinedScanner scanPreferences]];

    NSMutableArray *filePaths = [NSMutableArray array];
    [filePaths addObjectsFromArray:[self genFileItemArrayWithPaths:result withType:LMFileTypePreference]];
    filePaths = [self removeDupInArray:filePaths];
    group.filePaths = filePaths;
    return group;
}

- (LMFileGroup *)searchStates {
    [self sendDebugInnerScanNotification:[LMFileItem getLMFileTypeName:LMFileTypeState]];

    LMFileGroup *group = [[LMFileGroup alloc] init];
    group.fileType = LMFileTypeState;

    NSMutableArray *result = [self searchFiles:[LMSearchPath statePaths] options:kMcSearchByBundleID suffixRegex:nil fileGroup:group];
    // 补充扫描最近打开文档列表 (.sfl2 / .sfl3)，仅按 BundleID 精确匹配
    NSArray *recentDocMatches = [self searchFiles:[LMSearchPath recentDocumentPaths] options:kMcSearchByBundleID suffixRegex:nil fileGroup:group];
    [result addObjectsFromArray:recentDocMatches];

    [result addObjectsFromArray:[_predefinedScanner scanStates]];
    NSMutableArray *filePaths = [NSMutableArray array];
    [filePaths addObjectsFromArray:[self genFileItemArrayWithPaths:result withType:LMFileTypeState]];
    filePaths = [self removeDupInArray:filePaths];
    group.filePaths = filePaths;
    return group;
}

- (LMFileGroup *)searchCrashReporters {
    [self sendDebugInnerScanNotification:[LMFileItem getLMFileTypeName:LMFileTypeReporter]];

    LMFileGroup *group = [[LMFileGroup alloc] init];
    group.fileType = LMFileTypeReporter;

    NSArray *searchPaths = [LMSearchPath crashReportPaths];

    /*
     ([0-9a-fA-F-]{5,})匹配FF6CC5AF-BAB1-5F5B
     ([0-9]{4}(-[0-9]{1,2}){2})匹配日期
     兼容 macOS 12+ .ips 格式（如 AppName-2026-01-01-120000.ips）
     */
    NSMutableArray *result = [self searchFiles:searchPaths
                                       options:kMcSearchByName | kMcSearchByBundleID | kMcSearchByCompany
                                   suffixRegex:@"[_-](([0-9a-fA-F-]{5,})|([0-9]{4}(-[0-9]{1,2}){2})).*"
                                     fileGroup:group];
    [result addObjectsFromArray:[_predefinedScanner scanCrashReporters]];
    NSMutableArray *filePaths = [NSMutableArray array];
    [filePaths addObjectsFromArray:[self genFileItemArrayWithPaths:result withType:LMFileTypeReporter]];
    filePaths = [self removeDupInArray:filePaths];
    group.filePaths = filePaths;
    return group;
}

- (LMFileGroup *)searchLogs {
    [self sendDebugInnerScanNotification:[LMFileItem getLMFileTypeName:LMFileTypeLog]];

    LMFileGroup *group = [[LMFileGroup alloc] init];
    group.fileType = LMFileTypeLog;

    NSArray *searchPaths = [LMSearchPath logPaths];
    NSMutableArray *result = [self searchFiles:searchPaths options:kMcSearchByName | kMcSearchByBundleID | kMcSearchByCompany suffixRegex:nil fileGroup:group];
    [result addObjectsFromArray:[_predefinedScanner scanLogs]];
    NSMutableArray *filePaths = [NSMutableArray array];
    [filePaths addObjectsFromArray:[self genFileItemArrayWithPaths:result withType:LMFileTypeLog]];
    filePaths = [self removeDupInArray:filePaths];
    group.filePaths = filePaths;
    return group;
}

- (LMFileGroup *)searchSandboxs {
    [self sendDebugInnerScanNotification:[LMFileItem getLMFileTypeName:LMFileTypeSandbox]];

    LMFileGroup *group = [[LMFileGroup alloc] init];
    group.fileType = LMFileTypeSandbox;

    // 扫描 Containers、Group Containers 与 Application Scripts（仅按 BundleID 匹配确保安全）
    NSMutableArray<NSString *> *sandboxSearchPaths = [NSMutableArray array];
    [sandboxSearchPaths addObjectsFromArray:[LMSearchPath sandboxsPaths]];
    [sandboxSearchPaths addObjectsFromArray:[LMSearchPath groupContainerPaths]];
    [sandboxSearchPaths addObjectsFromArray:[LMSearchPath applicationScriptsPaths]];

    NSMutableArray *result = [self searchFiles:sandboxSearchPaths options:kMcSearchByBundleID suffixRegex:nil fileGroup:group];

    [result addObjectsFromArray:[self containerFromPlist]];
    [result addObjectsFromArray:[_predefinedScanner scanSandboxs]];

    NSMutableArray *filePaths = [NSMutableArray array];
    [filePaths addObjectsFromArray:[self genFileItemArrayWithPaths:result withType:LMFileTypeSandbox]];
    filePaths = [self removeDupInArray:filePaths];
    group.filePaths = filePaths;
    return group;
}

- (LMFileGroup *)searchLaunchDaemons:(NSMutableArray *)groups {
    [self sendDebugInnerScanNotification:[LMFileItem getLMFileTypeName:LMFileTypeDaemon]];

    LMFileGroup *group = [[LMFileGroup alloc] init];
    group.fileType = LMFileTypeDaemon;

    NSMutableSet<NSString *> *allSet = [NSMutableSet set];

    NSMutableSet<NSString *> *names = [NSMutableSet set];
    NSMutableSet<NSString *> *shortNames = [NSMutableSet set];
    NSMutableSet<NSString *> *bundleIDs = [NSMutableSet set];
    NSMutableSet<NSString *> *companies = [NSMutableSet set];
    NSMutableSet<NSString *> *bundlePaths = [NSMutableSet set];
    [self collectMatchTokensForGroup:group outNames:names outShortNames:shortNames outBundleIDs:bundleIDs outCompanyNames:companies outBundlePaths:bundlePaths];

    NSString *matchedNameFromXML = [self getMatchedNameFromXMLWithFileGroup:group];
    matchedNameFromXML = [[matchedNameFromXML stringByReplacingOccurrencesOfString:@" " withString:@""] lowercaseString];

    NSRegularExpression *bundleIDRegex = [self buildBundleIDRegexWithBundleIDs:bundleIDs extraToken:matchedNameFromXML suffixRegex:nil];
    BOOL selfIsAppleApp = [self.bundleID.lowercaseString hasPrefix:@"com.apple."];
    BOOL selfIsCleanerApp = [self.bundleID.lowercaseString hasPrefix:@"com.cleaner."];

    // 汇总当前应用所有已知目标路径（主/次 .app 路径 + 已扫到的支持文件等）
    NSMutableArray<NSString *> *knownTargetPaths = [NSMutableArray arrayWithArray:[bundlePaths allObjects]];
    for (LMFileGroup *existingGroup in groups) {
        for (LMFileItem *fileItem in existingGroup.filePaths) {
            if (fileItem.path.length > 0 && fileItem.path.pathComponents.count >= 3) {
                [knownTargetPaths addObject:fileItem.path];
            }
        }
    }

    // 遍历全局缓存的 LaunchAgents/LaunchDaemons plist 元数据，支持按文件名、Label、AssociatedBundleIdentifiers 与 Program 路径反查
    NSArray<NSDictionary *> *cachedEntries = [LMLocalApp cachedLaunchPlistEntries];
    for (NSDictionary *entry in cachedEntries) {
        NSString *plistPath = entry[@"path"];
        NSString *fileName = entry[@"fileName"];
        NSString *label = entry[@"label"];
        NSArray<NSString *> *assocBundleIDs = entry[@"associatedBundleIDs"];
        NSArray<NSString *> *programPaths = entry[@"programPaths"];

        // 安全守卫：不误伤系统与本软件自身的守护进程
        if (!selfIsAppleApp && ([fileName hasPrefix:@"com.apple."] || [label hasPrefix:@"com.apple."])) {
            continue;
        }
        if (!selfIsCleanerApp && ([fileName hasPrefix:@"com.cleaner."] || [label hasPrefix:@"com.cleaner."])) {
            continue;
        }

        BOOL matched = NO;

        if (bundleIDRegex) {
            NSString *fileNameNoExt = [fileName hasSuffix:@".plist"] ? [fileName substringToIndex:fileName.length - 6] : fileName;
            if ([self regex:bundleIDRegex matchesString:fileNameNoExt]
                || (label.length > 0 && [self regex:bundleIDRegex matchesString:label])) {
                matched = YES;
            }
        }

        if (!matched && assocBundleIDs.count > 0 && bundleIDs.count > 0) {
            for (NSString *assoc in assocBundleIDs) {
                for (NSString *bid in bundleIDs) {
                    if ([assoc isEqualToString:bid]
                        || ([bid containsString:@"."] && [assoc hasPrefix:[bid stringByAppendingString:@"."]])) {
                        matched = YES;
                        break;
                    }
                }
                if (matched) break;
            }
        }

        if (!matched && programPaths.count > 0) {
            for (NSString *progPath in programPaths) {
                for (NSString *targetPath in knownTargetPaths) {
                    if ([targetPath isEqualToString:progPath] || [targetPath isParentPath:progPath]) {
                        matched = YES;
                        break;
                    }
                }
                if (matched) break;
            }
        }

        if (matched) {
            [allSet addObject:plistPath];
            // 同步收集由该 LaunchDaemon 指向的 /Library/PrivilegedHelperTools 特权助手二进制
            for (NSString *progPath in programPaths) {
                if ([progPath hasPrefix:@"/Library/PrivilegedHelperTools/"]) {
                    struct stat st;
                    if (lstat([progPath fileSystemRepresentation], &st) == 0) {
                        [allSet addObject:progPath];
                    }
                }
            }
        }
    }

    // 直接扫描 /Library/PrivilegedHelperTools 中按 BundleID 命名的特权助手
    NSArray *helperMatches = [self searchFiles:[LMSearchPath privilegedHelperPaths] options:kMcSearchByBundleID suffixRegex:nil fileGroup:group];
    [allSet addObjectsFromArray:helperMatches];

    [allSet addObjectsFromArray:[_predefinedScanner scanLaunchDaemons]];
    [allSet addObjectsFromArray:[_pkgProvider scanLaunchDaemons]];

    NSMutableArray *filePaths = [NSMutableArray array];
    [filePaths addObjectsFromArray:[self genFileItemArrayWithPaths:[allSet allObjects] withType:LMFileTypeDaemon]];
    filePaths = [self removeDupInArray:filePaths];
    group.filePaths = filePaths;
    return group;
}

// 扫描其它文件
- (LMFileGroup *)searchOthers {
    [self sendDebugInnerScanNotification:[LMFileItem getLMFileTypeName:LMFileTypeOther]];

    LMFileGroup *group = [[LMFileGroup alloc] init];
    group.fileType = LMFileTypeOther;
    NSArray *searchPaths = [LMSearchPath otherPaths];
    NSArray *array1 = [self searchFiles:searchPaths options:kMcSearchByCompany | kMcSearchByName | kMcSearchByBundleID suffixRegex:nil fileGroup:group];

    NSArray *predefineds = [_predefinedScanner scanOthers];
    NSArray *pkgSearchs = [_pkgProvider scanOthers];
    
    NSInteger maxCount = array1.count + predefineds.count + pkgSearchs.count;
    NSMutableSet *resultSet = [[NSMutableSet alloc] initWithCapacity:(NSUInteger)maxCount];
    [resultSet addObjectsFromArray:array1];
    [resultSet addObjectsFromArray:predefineds];
    [resultSet addObjectsFromArray:pkgSearchs];

    // 特殊处理(目前是VMware有虚拟机文件需要删除)
    [resultSet addObjectsFromArray:[self searchCustomPath]];

    [self removeSubPathIfExist:resultSet];

    NSMutableArray<LMFileItem *> *filePaths = [NSMutableArray array];
    NSArray<LMFileItem *> *resultItem = [self genFileItemArrayWithPaths:resultSet.allObjects withType:LMFileTypeOther];
    [filePaths addObjectsFromArray:resultItem];

    // other类型默认是不勾选的，但从预定义扫描得到的item将其默认勾选。
    for (LMFileItem *item in filePaths) {
        for (NSString *predifineStr in predefineds) {
            if ([item.path isEqualToString:predifineStr]) {
                item.isSelected = YES;
                break;
            }
        }
    }
    group.filePaths = filePaths;
    return group;
}

- (NSArray *)searchCustomPath {
    if (_bundleID && [_bundleID isEqualToString:@"com.vmware.fusion"]) {
        NSString *directory = [@"~/" stringByExpandingTildeInPath];
        NSString *searchPath = [NSString stringWithFormat:@"%@%@", directory, @"/Virtual Machines.localized/"];
        NSFileManager *fileManager = [NSFileManager defaultManager];
        NSError *error = nil;
        NSArray *filePaths = [fileManager contentsOfDirectoryAtPath:searchPath error:&error];
        if (!filePaths || filePaths.count == 0) {
            return nil;
        }
        NSMutableArray *vmPaths = [NSMutableArray array];
        for (NSString *filePath in filePaths) {
            BOOL isDir = NO;
            NSString *path = [searchPath stringByAppendingPathComponent:filePath];
            [fileManager fileExistsAtPath:path isDirectory:(&isDir)];
            if (isDir && [[path pathExtension] isEqualToString:@"vmwarevm"]) {
                [vmPaths addObject:path];
            }
        }
        return [vmPaths copy];
    }
    if (_bundleID && [_bundleID isEqualToString:@"com.google.android.studio"]) {
        return [self findAndroidStudioRecentProjectsXMLFilePaths];
    }
    return nil;
}

- (NSArray<NSString *> *)findAndroidStudioRecentProjectsXMLFilePaths {
    NSArray *searchDirectorys = @[
            [@"~/Library/Application Support/Google" stringByExpandingTildeInPath],
            [@"~/Library/Preferences" stringByExpandingTildeInPath]
    ];

    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSMutableArray *resultPaths = [NSMutableArray array];
    for (NSString *directory in searchDirectorys) {
        NSArray<NSString *> *dirFiles = [fileManager contentsOfDirectoryAtPath:directory error:nil];
        if (dirFiles && dirFiles.count > 0) {
            NSString *matchPath = @"AndroidStudio*";
            NSPredicate *predicate = [NSPredicate predicateWithFormat:@"SELF like %@", matchPath];
            NSArray *results = [dirFiles filteredArrayUsingPredicate:predicate];
            for (NSString *matchFile in results) {
                NSString *recentProjectsXMLFilePath = [NSString stringWithFormat:@"%@/%@/options/recentProjects.xml", directory, matchFile];
                BOOL isDirectory = NO;
                if ([fileManager fileExistsAtPath:recentProjectsXMLFilePath isDirectory:&isDirectory]) {
                    if (!isDirectory) {
                        [resultPaths addObject:recentProjectsXMLFilePath];
                    }
                }
            }
        }
    }

    if (resultPaths.count > 0) {
        NSMutableSet *recentPathSet = [NSMutableSet set];
        for (NSString *recentXMLPath in resultPaths) {
            NSArray *recentPaths = [self findAndroidStudioRecentProjectsPathsFromXMLFile:recentXMLPath];
            [recentPathSet addObjectsFromArray:recentPaths];
        }
        return [recentPathSet allObjects];
    }
    return nil;
}

- (NSArray<NSString *> *)findAndroidStudioRecentProjectsPathsFromXMLFile:(NSString *)xmlFilePath {
    LMASRecentProjectsXMLParse *parse = [LMASRecentProjectsXMLParse new];
    return [parse parseXMLWithPath:xmlFilePath];
}


// 修复：严格按目录父子层级去重（isParentPath:），避免 containsString 误删同级前缀路径（如 LibTV 误删 LibTV-dev）
- (void)removeSubPathIfExist:(NSMutableSet *)resultSet {
    NSMutableArray *needRemoveArray = [[NSMutableArray alloc] init];
    for (NSString *outerItem in resultSet) {
        BOOL needRemove = NO;
        for (NSString *innerItem in resultSet) {
            if ([innerItem isEqualToString:outerItem]) {
                continue;
            }
            if ([innerItem isParentPath:outerItem]) {
                needRemove = YES;
                break;
            }
        }
        if (needRemove) {
            [needRemoveArray addObject:outerItem];
        }
    }

    if (needRemoveArray.count > 0) {
        for (NSString *needRemoveItem in needRemoveArray) {
            [resultSet removeObject:needRemoveItem];
        }
    }
}

- (NSMutableArray<LMFileItem *> *)removeDupInArray:(NSArray<LMFileItem *> *)array {
    NSMutableArray<LMFileItem *> *removeDupArray = [NSMutableArray array];
    for (NSUInteger i = 0; i < [array count]; i++) {
        LMFileItem *item = array[i];
        BOOL skip = NO;
        for (NSUInteger j = 0; j < [removeDupArray count]; j++) {
            if ([item.path isEqualToString:removeDupArray[j].path] || [[removeDupArray[j] path] isParentPath:item.path]) {
                skip = YES;
                break;
            }

            if ([item.path isParentPath:[removeDupArray[j] path]]) {
                removeDupArray[j] = item;
                skip = YES;
                break;
            }
        }
        if (!skip) {
            [removeDupArray addObject:item];
        }
    }
    return removeDupArray;
}


- (NSArray<LMFileItem *> *)genFileItemArrayWithPaths:(NSArray *)array withType:(LMFileType)fileType {
    NSMutableArray<LMFileItem *> *itemArray = [[NSMutableArray alloc] init];
    for (NSString *path in array) {
        LMFileItem *item = [LMFileItem itemWithPath:path withType:fileType];
        item.isSelected = !(fileType == LMFileTypeOther);
        [itemArray addObject:item];
    }
    return [itemArray copy];
}

// 简单 merge: (还未扫描残留), 需要全量扫描.
- (void)simpleMerge:(LMLocalApp *)mergedApp {
    BOOL replaceUsingApp = NO;
    if (!self.lastUsedDate && !mergedApp.lastUsedDate) {
        if ([self compareVersion:self.version to:mergedApp.version] == NSOrderedAscending) {
            replaceUsingApp = YES;
        }
    } else if (self.lastUsedDate && mergedApp.lastUsedDate) {
        if ([self.lastUsedDate compare:mergedApp.lastUsedDate] == NSOrderedAscending) {
            replaceUsingApp = YES;
        }
    } else if (!self.lastUsedDate && mergedApp.lastUsedDate) {
        replaceUsingApp = YES;
    }

    LMLocalApp *otherApp;
    if (replaceUsingApp) {
        otherApp = [self copy];
        _appName = mergedApp.appName;
        _showName = mergedApp.showName;
        _executableName = mergedApp.executableName;
        _version = mergedApp.version;
        _bundlePath = mergedApp.bundlePath;
        _infoDict = nil;
        _lastUsedDate = [[LMDateWrapper alloc] initWithDate:mergedApp.lastUsedDate];
    } else {
        otherApp = mergedApp;
    }

    @synchronized (self) {
        if (!self->_otherSameBundleApps) {
            _otherSameBundleApps = [[NSMutableArray alloc] init];
        }
        [_otherSameBundleApps addObject:otherApp];
    }
}

// 增量 merge: merge 的两个 app,有一个没有扫描完毕. 需要重新扫描这个 app
- (void)resetScanStateMerge:(LMLocalApp *)app {
    NSLog(@"%s : app1 path:%@, app2 path :%@ ", __FUNCTION__, self.bundlePath, app.bundlePath);
    self.isScanComplete = NO;
    app.isScanComplete = NO;
    [self simpleMerge:app];
    @synchronized (self) {
        _fileItemGroup = nil;
    }
}

// merge 的两个 app 都扫描结束了
- (void)bothScanCompleteMerge:(LMLocalApp *)app {
    NSLog(@"%s : app1 path:%@, app2 path :%@ ", __FUNCTION__, self.bundlePath, app.bundlePath);

    [self simpleMerge:app];
    for (LMFileGroup *group in app.fileItemGroup) {
        LMFileGroup *dstGroup = [self groupByType:group.fileType];
        [dstGroup merge:group];
    }
}


- (NSComparisonResult)compareVersion:(NSString *)version1 to:(NSString *)version2 {
    NSString *version1_highest = [version1 componentsSeparatedByString:@"."][0];
    NSString *version2_highest = [version2 componentsSeparatedByString:@"."][0];
    NSInteger v1 = [version1_highest integerValue];
    NSInteger v2 = [version2_highest integerValue];
    if (v2 > v1) {
        return NSOrderedAscending;
    } else if (v2 < v1) {
        return NSOrderedDescending;
    } else {
        return NSOrderedSame;
    }
}


#pragma mark - Helpers & Matching Engine

// 判断是否已经存在该目录(包括逻辑上层次包含)
static BOOL filepathExistsAtGroup(LMFileItem *fileItem, LMFileGroup *group) {
    NSArray<LMFileItem *> *items = group.filePaths;
    if ([group containsPath:fileItem.path]) {
        return YES;
    }

    for (int idx = (int) [items count] - 1; idx >= 0; idx--) {
        LMFileItem *currentItem = [items objectAtIndex:idx];

        if ([currentItem.path isParentPath:fileItem.path]) {
            return YES;
        }

        if ([fileItem.path isParentPath:currentItem.path]) {
            [group removeItemAtIndex:idx];
        }
    }
    return NO;
}

// 通过分析容器元数据 plist 检索用户沙盒目录（同时兼容 macOS 11+ .com.apple.containermanagerd.metadata.plist 与旧版 Container.plist）
- (NSMutableArray *)containerFromPlist {
    NSMutableArray *result = [[NSMutableArray alloc] init];
    NSFileManager *fileManager = [NSFileManager defaultManager];
    NSString *containerPath = [@"~/Library/Containers" stringByExpandingTildeInPath];
    NSArray *subPaths = [fileManager contentsOfDirectoryAtPath:containerPath error:NULL];

    NSMutableSet<NSString *> *allBundlePaths = [NSMutableSet set];
    NSMutableSet<NSString *> *allBundleIDs = [NSMutableSet set];
    for (LMLocalApp *app in [self allAppsIncludingMerged]) {
        if (app.bundlePath.length > 0) {
            [allBundlePaths addObject:app.bundlePath];
        }
        if (app.bundleID.length > 0) {
            [allBundleIDs addObject:app.bundleID.lowercaseString];
        }
    }

    for (NSString *subPath in subPaths) {
        @autoreleasepool {
            NSString *containerDir = [containerPath stringByAppendingPathComponent:subPath];
            BOOL matched = NO;

            // 1. macOS 11+ 容器元数据：.com.apple.containermanagerd.metadata.plist
            NSString *modernPlistPath = [containerDir stringByAppendingPathComponent:@".com.apple.containermanagerd.metadata.plist"];
            NSDictionary *modernDict = [NSDictionary dictionaryWithContentsOfFile:modernPlistPath];
            if ([modernDict isKindOfClass:[NSDictionary class]]) {
                id mcmId = modernDict[@"MCMMetadataIdentifier"];
                if ([mcmId isKindOfClass:[NSString class]]) {
                    NSString *lowerMcmId = [((NSString *)mcmId) lowercaseString];
                    for (NSString *bid in allBundleIDs) {
                        if ([lowerMcmId isEqualToString:bid]
                            || ([bid containsString:@"."] && [lowerMcmId hasPrefix:[bid stringByAppendingString:@"."]])) {
                            matched = YES;
                            break;
                        }
                    }
                }
            }

            // 2. 旧版 Container.plist 兜底（修复 rangeBundle.length 误判并兼容所有合并子包路径）
            if (!matched) {
                NSString *plistPath = [containerDir stringByAppendingPathComponent:@"Container.plist"];
                NSDictionary *plistDict = [NSDictionary dictionaryWithContentsOfFile:plistPath];
                NSDictionary *info = [plistDict[@"SandboxProfileDataValidationInfo"] isKindOfClass:[NSDictionary class]] ? plistDict[@"SandboxProfileDataValidationInfo"] : nil;
                NSDictionary *params = [info[@"SandboxProfileDataValidationParametersKey"] isKindOfClass:[NSDictionary class]] ? info[@"SandboxProfileDataValidationParametersKey"] : nil;

                if (params) {
                    id rawDyldPath = params[@"application_dyld_paths"];
                    NSString *bundlePathVal = [params[@"application_bundle"] isKindOfClass:[NSString class]] ? params[@"application_bundle"] : nil;

                    for (NSString *targetBundlePath in allBundlePaths) {
                        if (bundlePathVal.length > 0 && ([bundlePathVal isEqualToString:targetBundlePath] || [targetBundlePath isParentPath:bundlePathVal])) {
                            matched = YES;
                            break;
                        }
                        if ([rawDyldPath isKindOfClass:[NSString class]]) {
                            NSString *dyldStr = (NSString *)rawDyldPath;
                            if ([dyldStr hasPrefix:targetBundlePath]) {
                                matched = YES;
                                break;
                            }
                        } else if ([rawDyldPath isKindOfClass:[NSArray class]]) {
                            for (id entry in (NSArray *)rawDyldPath) {
                                if ([entry isKindOfClass:[NSString class]] && [((NSString *)entry) hasPrefix:targetBundlePath]) {
                                    matched = YES;
                                    break;
                                }
                            }
                            if (matched) break;
                        }
                    }
                }
            }

            if (matched) {
                [result addObject:containerDir];
            }
        }
    }
    return result;
}


enum {
    kMcSearchByName = 1,
    kMcSearchByBundleID = 1 << 1,
    kMcSearchByCompany = 1 << 2,
};


- (NSString *)getMatchedNameFromXMLWithFileGroup:(LMFileGroup *)group {
    LMUninstallXMLParseManager *mananger = [LMUninstallXMLParseManager sharedManager];
    for (LMUninstallItem *item in mananger.uninstallItems) {
        if ([item.bundleId isEqualToString:self.bundleID]) {
            switch (group.fileType) {
                case LMFileTypeSupport:
                    return item.applicationSupportName;
                case LMFileTypeSandbox:
                    return item.containerName;
                case LMFileTypeCache:
                    return item.cacheName;
                case LMFileTypePreference:
                    return item.preferenceName;
                case LMFileTypeLog:
                    return item.logName;
                case LMFileTypeOther:
                    return item.otherName;
                case LMFileTypeReporter:
                    return item.crashReporterName;
                case LMFileTypeDaemon:
                    return item.launchServiceName;
                default:
                    return @"";
            }
        }
    }
    return @"";
}

- (NSArray<LMLocalApp *> *)allAppsIncludingMerged {
    NSMutableArray<LMLocalApp *> *apps = [NSMutableArray arrayWithObject:self];
    NSArray<LMLocalApp *> *others = self.otherSameBundleApps;
    if (others.count > 0) {
        [apps addObjectsFromArray:others];
    }
    return apps;
}

+ (NSSet<NSString *> *)genericNameStopWords {
    static NSSet<NSString *> *stopWords = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        stopWords = [NSSet setWithArray:@[
            @"app", @"application", @"applications", @"helper", @"client", @"electron",
            @"electronhelper", @"mac", @"macos", @"osx", @"darwin", @"desktop", @"main",
            @"bin", @"exec", @"launcher", @"installer", @"uninstaller", @"updater",
            @"service", @"daemon", @"agent", @"plugin", @"plugins", @"extension",
            @"framework", @"library", @"system", @"apple", @"com", @"org", @"net",
            @"io", @"dev", @"pro", @"lite", @"beta", @"alpha", @"test", @"demo",
            @"default", @"shared", @"common", @"data", @"cache", @"caches", @"logs",
            @"log", @"temp", @"tmp", @"config", @"settings", @"preferences", @"support",
            @"webkit", @"cookies", @"containers", @"sandbox", @"resources", @"contents",
            @"info", @"index", @"start", @"run", @"java", @"python", @"node", @"ruby",
            @"perl", @"shell", @"bash", @"zsh", @"sh", @"wrapper", @"runtime", @"gui", @"cli"
        ]];
    });
    return stopWords;
}

+ (NSSet<NSString *> *)genericCompanyStopWords {
    static NSSet<NSString *> *companyStopWords = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        companyStopWords = [NSSet setWithArray:@[
            @"apple", @"com", @"org", @"net", @"io", @"co", @"app", @"mac", @"dev",
            @"github", @"gitlab", @"electron", @"tauri", @"flutter", @"unity3d",
            @"company", @"example", @"my", @"local", @"localhost", @"unknown",
            @"default", @"test", @"personal", @"user", @"client", @"desktop"
        ]];
    });
    return companyStopWords;
}

static BOOL containsNonASCIIChar(NSString *str) {
    for (NSUInteger i = 0; i < str.length; i++) {
        if ([str characterAtIndex:i] > 0x7F) {
            return YES;
        }
    }
    return NO;
}

- (void)addCandidateName:(nullable NSString *)rawName
                toNames:(NSMutableSet<NSString *> *)outNames
           toShortNames:(NSMutableSet<NSString *> *)outShortNames {
    if (![rawName isKindOfClass:[NSString class]] || rawName.length == 0) {
        return;
    }
    NSString *norm = [[rawName stringByReplacingOccurrencesOfString:@" " withString:@""] lowercaseString];
    if (norm.length < 2) {
        return;
    }
    if ([[LMLocalApp genericNameStopWords] containsObject:norm]) {
        return;
    }
    if (norm.length >= 3 || containsNonASCIIChar(norm)) {
        [outNames addObject:norm];
    } else {
        // 2 字符 ASCII 名称（如 qq）仅做严格匹配，防止前缀误伤
        [outShortNames addObject:norm];
    }
}

- (void)collectMatchTokensForGroup:(LMFileGroup *)group
                          outNames:(NSMutableSet<NSString *> *)outNames
                     outShortNames:(NSMutableSet<NSString *> *)outShortNames
                      outBundleIDs:(NSMutableSet<NSString *> *)outBundleIDs
                   outCompanyNames:(NSMutableSet<NSString *> *)outCompanyNames
                    outBundlePaths:(NSMutableSet<NSString *> *)outBundlePaths {
    NSSet<NSString *> *companyStopWords = [LMLocalApp genericCompanyStopWords];
    NSSet<NSString *> *tldTokens = [NSSet setWithArray:@[@"com", @"co", @"org", @"net", @"cn", @"io", @"gov", @"edu"]];

    for (LMLocalApp *app in [self allAppsIncludingMerged]) {
        if (app.bundlePath.length > 0) {
            [outBundlePaths addObject:app.bundlePath];
            NSString *diskName = [[app.bundlePath lastPathComponent] stringByDeletingPathExtension];
            [self addCandidateName:diskName toNames:outNames toShortNames:outShortNames];
        }

        [self addCandidateName:app.appName toNames:outNames toShortNames:outShortNames];
        [self addCandidateName:app.showName toNames:outNames toShortNames:outShortNames];
        [self addCandidateName:app.executableName toNames:outNames toShortNames:outShortNames];

        // 补充读取未本地化的 CFBundleDisplayName
        id rawDisplayName = app.infoDict[@"CFBundleDisplayName"];
        if ([rawDisplayName isKindOfClass:[NSString class]]) {
            [self addCandidateName:(NSString *)rawDisplayName toNames:outNames toShortNames:outShortNames];
        }

        if (app.bundleID.length > 0) {
            NSString *normBid = [[app.bundleID stringByReplacingOccurrencesOfString:@" " withString:@""] lowercaseString];
            if (normBid.length > 0) {
                [outBundleIDs addObject:normBid];
            }

            NSArray<NSString *> *bundleComponents = [normBid componentsSeparatedByString:@"."];
            // 补充 BundleID 末段作为候选名（例如 com.xxx.libtv-desktop -> libtv-desktop）
            if (bundleComponents.count >= 2) {
                NSString *lastSegment = [bundleComponents lastObject];
                if (lastSegment.length >= 3) {
                    [self addCandidateName:lastSegment toNames:outNames toShortNames:outShortNames];
                }
            }

            // 放宽公司名提取条件至 >= 3 段（兼容 com.google.android.studio、cn.com.company.app 等）
            if (bundleComponents.count >= 3) {
                NSString *candidateCompany = bundleComponents[1];
                if (bundleComponents.count >= 4 && [tldTokens containsObject:candidateCompany]) {
                    candidateCompany = bundleComponents[2];
                }
                if (candidateCompany.length >= 3 && ![companyStopWords containsObject:candidateCompany]) {
                    [outCompanyNames addObject:candidateCompany];
                }
            }
            if ([app.bundleID isEqualToString:@"com.jetbrains.apps.activator"]) {
                [outCompanyNames addObject:@"jetbrains"];
            }
        }
    }

    NSString *matchedNameFromXML = [self getMatchedNameFromXMLWithFileGroup:group];
    if (matchedNameFromXML.length > 0) {
        [self addCandidateName:matchedNameFromXML toNames:outNames toShortNames:outShortNames];
    }
}

- (nullable NSRegularExpression *)compileRegexPattern:(NSString *)pattern {
    if (pattern.length == 0) {
        return nil;
    }
    NSError *error = nil;
    NSRegularExpression *regex = [NSRegularExpression regularExpressionWithPattern:pattern
                                                                           options:NSRegularExpressionCaseInsensitive
                                                                             error:&error];
    if (error) {
        NSLog(@"%s regex compile error for pattern %@: %@", __FUNCTION__, pattern, error);
        return nil;
    }
    return regex;
}

- (BOOL)regex:(nullable NSRegularExpression *)regex matchesString:(NSString *)target {
    if (!regex || target.length == 0) {
        return NO;
    }
    NSRange range = [regex rangeOfFirstMatchInString:target options:0 range:NSMakeRange(0, target.length)];
    return range.location == 0 && range.length == target.length;
}

- (NSString *)safeNameSuffixRegex {
    // 允许：精确匹配、任意点后缀（.plist/.ShipIt 等）、常见 Electron/macOS 衍生后缀（-updater/_cache/-helper 等）、副本编号 (1)
    // 同时避免把 "VS Code" 误匹配为 "VS Code - Insiders" 或 "WeChat" 误匹配为 "WeChat-Work"
    return @"(\\..*|([._-](updater|autoupdate|auto-update|squirrel|shipit|helper|cache|caches|log|logs|crash|crashpad|data|storage|service|daemon|agent|renderer|gpu|plugin|plugins|worker|sync|backup|temp|tmp|config|settings|prefs|preferences|state|db|notifications|launcher|installer|uninstaller|monitor|tray|menubar|widget|extension|cli|ipc|socket|lock|pid)([._-].*)?)|(\\([0-9]+\\)))?";
}

- (nullable NSRegularExpression *)buildNameRegexWithTokens:(NSSet<NSString *> *)tokens suffixRegex:(nullable NSString *)suffixRegex {
    if (tokens.count == 0) {
        return nil;
    }
    NSMutableArray<NSString *> *escaped = [NSMutableArray arrayWithCapacity:tokens.count];
    for (NSString *t in tokens) {
        if (t.length > 0) {
            [escaped addObject:[NSString stringWithFormat:@"(%@)", regexEscape(t)]];
        }
    }
    if (escaped.count == 0) {
        return nil;
    }
    NSString *joined = [escaped componentsJoinedByString:@"|"];
    NSString *footer = (suffixRegex.length > 0) ? suffixRegex : [self safeNameSuffixRegex];
    NSString *pattern = [NSString stringWithFormat:@"^(%@)%@$", joined, footer];
    return [self compileRegexPattern:pattern];
}

- (nullable NSRegularExpression *)buildShortNameRegexWithTokens:(NSSet<NSString *> *)tokens suffixRegex:(nullable NSString *)suffixRegex {
    if (tokens.count == 0) {
        return nil;
    }
    NSMutableArray<NSString *> *escaped = [NSMutableArray arrayWithCapacity:tokens.count];
    for (NSString *t in tokens) {
        if (t.length > 0) {
            [escaped addObject:[NSString stringWithFormat:@"(%@)", regexEscape(t)]];
        }
    }
    if (escaped.count == 0) {
        return nil;
    }
    NSString *joined = [escaped componentsJoinedByString:@"|"];
    NSString *footer = (suffixRegex.length > 0) ? suffixRegex : @"(\\.(plist|log|db|sqlite|binarycookies|savedstate|sfl[0-9]*|app|crash|ips|diag))?";
    NSString *pattern = [NSString stringWithFormat:@"^(%@)%@$", joined, footer];
    return [self compileRegexPattern:pattern];
}

- (nullable NSRegularExpression *)buildBundleIDRegexWithBundleIDs:(NSSet<NSString *> *)bundleIDs
                                                       extraToken:(nullable NSString *)extraToken
                                                      suffixRegex:(nullable NSString *)suffixRegex {
    NSMutableArray<NSString *> *normalParts = [NSMutableArray array];
    NSMutableArray<NSString *> *shortParts = [NSMutableArray array];

    NSMutableSet<NSString *> *allTokens = [bundleIDs mutableCopy];
    if (extraToken.length > 0) {
        [allTokens addObject:extraToken];
    }

    for (NSString *bid in allTokens) {
        if (bid.length == 0) continue;
        // 历史安全守卫（FinalShell bundleId = "st"）：无点号且长度 < 4 的 ID 禁止宽松通配
        if (![bid containsString:@"."] && bid.length < 4) {
            [shortParts addObject:[NSString stringWithFormat:@"(%@)", regexEscape(bid)]];
        } else {
            [normalParts addObject:[NSString stringWithFormat:@"(%@)", regexEscape(bid)]];
        }
    }

    NSMutableArray<NSString *> *branches = [NSMutableArray array];
    if (normalParts.count > 0) {
        NSString *joined = [normalParts componentsJoinedByString:@"|"];
        // 支持多段前缀（如 TeamID.group.<bundleID>）及点/连字符/下划线后缀（如 .ShipIt、-updater、_cache）
        NSString *footer = (suffixRegex.length > 0) ? suffixRegex : @"([._-].*)?";
        [branches addObject:[NSString stringWithFormat:@"(([a-z0-9_-]+\\.)*(%@)%@)", joined, footer]];
    }
    if (shortParts.count > 0) {
        NSString *joined = [shortParts componentsJoinedByString:@"|"];
        NSString *footer = (suffixRegex.length > 0) ? suffixRegex : @"(\\.(plist|savedstate|binarycookies|sfl[0-9]*))?";
        [branches addObject:[NSString stringWithFormat:@"((%@)%@)", joined, footer]];
    }

    if (branches.count == 0) {
        return nil;
    }
    NSString *pattern = [NSString stringWithFormat:@"^(%@)$", [branches componentsJoinedByString:@"|"]];
    return [self compileRegexPattern:pattern];
}

/*
 paths:检索的目录
 options:检索方式的掩码
 suffixRegex:结尾处的正则
 所有匹配对大小写,空白均不敏感
 fileGroup: 通过判断文件类型获取XML中匹配的名称
 */
- (NSMutableArray *)searchFiles:(NSArray *)paths options:(int)options suffixRegex:(NSString *)suffixRegex fileGroup:(LMFileGroup *)group {
#ifdef DebugAppUninstallScanBySerial
    NSLog(@"%s paths:%@, option:%d, regex:%@", __FUNCTION__, paths, options, suffixRegex);
#endif
    NSMutableArray *resultArray = [[NSMutableArray alloc] init];
    NSFileManager *fileManager = [NSFileManager defaultManager];

    NSMutableSet<NSString *> *candidateNames = [NSMutableSet set];
    NSMutableSet<NSString *> *candidateShortNames = [NSMutableSet set];
    NSMutableSet<NSString *> *candidateBundleIDs = [NSMutableSet set];
    NSMutableSet<NSString *> *candidateCompanyNames = [NSMutableSet set];
    NSMutableSet<NSString *> *candidateBundlePaths = [NSMutableSet set];
    [self collectMatchTokensForGroup:group
                            outNames:candidateNames
                       outShortNames:candidateShortNames
                        outBundleIDs:candidateBundleIDs
                     outCompanyNames:candidateCompanyNames
                      outBundlePaths:candidateBundlePaths];

    NSString *matchedNameFromXML = [self getMatchedNameFromXMLWithFileGroup:group];
    matchedNameFromXML = [[matchedNameFromXML stringByReplacingOccurrencesOfString:@" " withString:@""] lowercaseString];

    NSRegularExpression *nameRegex = (options & kMcSearchByName) ? [self buildNameRegexWithTokens:candidateNames suffixRegex:suffixRegex] : nil;
    NSRegularExpression *shortNameRegex = (options & kMcSearchByName) ? [self buildShortNameRegexWithTokens:candidateShortNames suffixRegex:suffixRegex] : nil;
    NSRegularExpression *bundleIDRegex = (options & kMcSearchByBundleID) ? [self buildBundleIDRegexWithBundleIDs:candidateBundleIDs extraToken:matchedNameFromXML suffixRegex:suffixRegex] : nil;

    if (group.fileType == LMFileTypeSupport) {
        // MacBooster在support下有两个文件夹：MacBoosterMini 和MacBoosterAB
        if ([self.appName containsString:@"MacBooster"]) {
            NSString *path = [[@"~/Library/Application Support" stringByExpandingTildeInPath] stringByAppendingPathComponent:@"MacBoosterAB"];
            if ([fileManager fileExistsAtPath:path]) {
                [resultArray addObject:path];
            }
        }
    }

    NSString *userLibraryPath = [@"~/Library" stringByExpandingTildeInPath];
    NSSet<NSString *> *protectedLibraryDirs = [LMSearchPath protectedLibrarySubdirNames];
    BOOL selfIsAppleApp = [self.bundleID.lowercaseString hasPrefix:@"com.apple."];
    BOOL selfIsCleanerApp = [self.bundleID.lowercaseString hasPrefix:@"com.cleaner."];

    for (NSString *namePath in paths) {
        NSArray *subNames = [fileManager contentsOfDirectoryAtPath:namePath error:NULL];
        BOOL isLibraryRoot = ([namePath isEqualToString:@"/Library"] || [namePath isEqualToString:userLibraryPath]);

        for (NSString *subName in subNames) {
            NSString *matchSubName = [[subName stringByReplacingOccurrencesOfString:@" " withString:@""] lowercaseString];
            if (matchSubName.length == 0) {
                continue;
            }

            // 安全守卫：扫描 /Library 与 ~/Library 根目录时绝不匹配系统保留子目录
            if (isLibraryRoot && [protectedLibraryDirs containsObject:matchSubName]) {
                continue;
            }

            // 安全守卫：不误匹配系统与自身残留文件
            if (!selfIsAppleApp && [matchSubName hasPrefix:@"com.apple."]) {
                continue;
            }
            if (!selfIsCleanerApp && [matchSubName hasPrefix:@"com.cleaner."]) {
                continue;
            }

            NSString *subPath = [namePath stringByAppendingPathComponent:subName];

            // 1. 按名称匹配（包含所有合并子包名与安全衍生后缀）
            if ((options & kMcSearchByName)
                && ([self regex:nameRegex matchesString:matchSubName]
                    || [self regex:shortNameRegex matchesString:matchSubName])) {
                [resultArray addObject:subPath];
                continue;
            }

            // 2. 按 BundleID 匹配
            if ((options & kMcSearchByBundleID) && [self regex:bundleIDRegex matchesString:matchSubName]) {
                [resultArray addObject:subPath];
                continue;
            }

            // 3. 按公司名子目录二级检索（兼容如 Microsoft/Edge 等去公司前缀子目录）
            if ((options & kMcSearchByCompany) && [candidateCompanyNames containsObject:matchSubName]) {
                NSMutableSet<NSString *> *strippedSubNames = [NSMutableSet set];
                for (NSString *cand in candidateNames) {
                    if ([cand hasPrefix:matchSubName] && cand.length > matchSubName.length) {
                        NSString *remainder = [cand substringFromIndex:matchSubName.length];
                        remainder = [remainder stringByTrimmingCharactersInSet:[NSCharacterSet characterSetWithCharactersInString:@"._-"]];
                        if (remainder.length >= 3 && ![[LMLocalApp genericNameStopWords] containsObject:remainder]) {
                            [strippedSubNames addObject:remainder];
                        }
                    }
                }
                NSRegularExpression *strippedNameRegex = [self buildNameRegexWithTokens:strippedSubNames suffixRegex:suffixRegex];

                NSArray *thirdSubs = [fileManager contentsOfDirectoryAtPath:subPath error:NULL];
                for (NSString *thirdItem in thirdSubs) {
                    NSString *matchThirdName = [[thirdItem stringByReplacingOccurrencesOfString:@" " withString:@""] lowercaseString];
                    if ([self regex:nameRegex matchesString:matchThirdName]
                        || [self regex:shortNameRegex matchesString:matchThirdName]
                        || [self regex:bundleIDRegex matchesString:matchThirdName]
                        || [self regex:strippedNameRegex matchesString:matchThirdName]) {
                        NSString *thirdPath = [subPath stringByAppendingPathComponent:thirdItem];
                        [resultArray addObject:thirdPath];
                    }
                }
            }
        }
    }

    return resultArray;
}

// 转义正则表达中的特殊字符
NS_INLINE NSString *regexEscape(NSString *string) {
    if (string.length == 0) {
        return @"";
    }

    NSMutableString *result = [string mutableCopy];
    NSArray *escapes = @[@"\\", @"/", @"|", @"{", @"}", @"(", @")", @"[", @"]", @"*", @".", @"?", @"+", @"^", @"$"];
    for (NSString *aChar in escapes) {
        NSString *escapeChar = [@"\\" stringByAppendingString:aChar];
        [result replaceOccurrencesOfString:aChar withString:escapeChar options:0 range:NSMakeRange(0, [result length])];
    }

    return result;
}

- (id)copyWithZone:(NSZone *)zone {
    LMLocalApp *model = [[LMLocalApp allocWithZone:zone] init];
    model->_bundleID = _bundleID;
    model->_appName = _appName;
    model->_showName = _showName;
    model->_executableName = _executableName;
    model->_version = _version;
    model->_bundlePath = _bundlePath;
    model->_bundleSize = _bundleSize;
    model->_lastUsedDate = _lastUsedDate;
    model->_isScanComplete = _isScanComplete;
    model->_fileItemGroup = [NSMutableArray array];
    model->_predefinedScanner = _predefinedScanner;
    model->_pkgProvider = _pkgProvider;
    NSArray<LMFileGroup *> *groups = self.fileItemGroup;
    for (NSUInteger i = 0; i < [groups count]; i++) {
        [model->_fileItemGroup addObject:[groups[i] copy]];
    }
    return model;
}


@end
