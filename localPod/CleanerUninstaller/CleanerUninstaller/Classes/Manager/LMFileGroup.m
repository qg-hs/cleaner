//
//  LMFileGroup.m
//  CleanerUninstaller
//
//  
//  Copyright © 2018 Tencent. All rights reserved.
//

#import "LMFileGroup.h"
#import <QMCoreFunction/NSString+Extension.h>
#import <QMCoreFunction/McCoreFunction.h>
#import <QMCoreFunction/LoginItemManager.h>
#import <sys/stat.h>
#import <unistd.h>


@interface LMFileGroup () {
    NSMutableArray<LMFileItem *> *_fileItems;
    NSInteger _totalSize;
}


@end

@implementation LMFileGroup

- (instancetype)init {
    self = [super init];
    if (self) {
        _fileItems = [[NSMutableArray alloc] init];
        _totalSize = 0;
    }
    return self;
}

- (NSControlStateValue)selectedState {
    NSInteger selectedCount = [self selectedCount];

    if (selectedCount == 0) {
        return NSOffState;
    }

    if (selectedCount == self.filePaths.count) {
        return NSOnState;
    }

    return NSMixedState;
}

- (NSInteger)selectedCount {
    NSInteger selectedCount = 0;
    for (LMFileItem *item in self.filePaths) {
        if (item.isSelected) {
            selectedCount++;
        }
    }
    return selectedCount;
}

- (NSInteger)selectedSize {
    NSInteger size = 0;
    for (LMFileItem *item in self.filePaths) {
        if (item.isSelected) {
            size += item.size;
        }
    }
    return size;
}


- (NSString *)description {
    return [NSString stringWithFormat:@"GroupType: %ld, items:%@", (long)self.fileType, self.filePaths];
}

- (NSArray<LMFileItem *> *)filePaths {
    @synchronized (self) {
        return [_fileItems copy];
    }
}


- (void)setFilePaths:(NSArray<LMFileItem *> *)filePaths {
    @synchronized (self) {
        _fileItems = [filePaths mutableCopy];
        _totalSize = 0;
        for (LMFileItem *item in _fileItems) {
            _totalSize = _totalSize + item.size;
        }
    }
}

// _totalSize的大小 是 merge, addItem, removeItem时改变.
- (NSInteger)totalSize {
    @synchronized (self) {
        if (_totalSize < 0) {
            NSLog(@"warnging _totalsize is %ld, reset to 0,", (long) _totalSize);
            _totalSize = 0;
        }
        return _totalSize;
    }
}

- (BOOL)containsPath:(NSString *)path {
    NSArray<LMFileItem *> *paths = self.filePaths;
    for (NSUInteger i = 0; i < [paths count]; i++) {
        if ([path isEqualToString:paths[i].path]) {
            return YES;
        }
    }
    return NO;
}

- (void)merge:(LMFileGroup *)group {
    for (LMFileItem *item in group.filePaths) {
        if ([self containsPath:item.path]) {
            continue;
        }

        BOOL isParent = NO;
        @synchronized (self) {
            for (NSUInteger i = 0; i < [_fileItems count]; i++) {
                LMFileItem *selfItem = _fileItems[i];

                if ([selfItem.path isParentPath:item.path]) {
                    isParent = YES;
                    break;
                }

                if ([item.path isParentPath:selfItem.path]) {
                    _totalSize -= _fileItems[i].size;
                    _totalSize += item.size;
                    _fileItems[i] = item;
                    isParent = YES;
                }
            }
        }
        if (isParent) {
            continue;
        }

        [self addFileItem:item];
    }
}

- (void)removeItem:(LMFileItem *)item {
    @synchronized (self) {
        if ([_fileItems containsObject:item]) {
            [_fileItems removeObject:item];
            _totalSize -= item.size;
        }
    }
}

- (void)removeItemAtIndex:(NSUInteger)index {
    @synchronized (self) {
        if ([_fileItems count] > index) {
            _totalSize -= _fileItems[index].size;
            [_fileItems removeObjectAtIndex:index];
        }
    }
}

- (void)addFileItem:(LMFileItem *)item {
    @synchronized (self) {
        [_fileItems addObject:item];
        _totalSize += item.size;
    }
}

- (void)delSelectedItem:(void (^)(LMFileItem *deletedItem))itemDeletedHandler {
    NSMutableArray<LMFileItem *> *removedObjects = [NSMutableArray array];
    NSArray<LMFileItem *> *itemsSnapshot = self.filePaths;

    for (LMFileItem *item in itemsSnapshot) {
        if (!item.isSelected) {
            continue;
        }
        NSLog(@"%s %@", __FUNCTION__, item.path);

        BOOL stillNeedRemoveFile = TRUE;
        if (item.type == LMFileTypeBundle) {
            // 进程清理已统一在 LMLocalApp delSelectedItem 最前置阶段执行
        } else if (item.type == LMFileTypeDaemon) {
            [self launchUnloadItem:item];
        } else if (item.type == LMFileTypeKextWithBundleId) {
            stillNeedRemoveFile = FALSE;
            [self uninstallKextItemWithBunldId:item];
        } else if (item.type == LMFileTypeKextWithPath) {
            stillNeedRemoveFile = FALSE;
            [self uninstallKextItemWithPath:item];
        } else if (item.type == LMFileTypeSignal) {
            stillNeedRemoveFile = FALSE;
            [self signalKillItem:item];
        } else if (item.type == LMFileTypeLoginItem) {
            stillNeedRemoveFile = FALSE;
            [self removeLoginItemBy:item];
        }

        BOOL deleteSucceeded = YES;
        if (stillNeedRemoveFile && [self isFileExist:item.path]) {
            if (_fileType == LMFileTypeOther) {
                [[McCoreFunction shareCoreFuction] cleanItemAtPath:item.path array:nil removeType:McCleanMoveTrashRoot];
            } else {
                [[McCoreFunction shareCoreFuction] cleanItemAtPath:item.path array:nil removeType:McCleanRemoveRoot];
            }

            // 校验真实删除结果，若仍存在则走 NSFileManager 兜底并记录具体错误
            if ([self isFileExist:item.path]) {
                NSError *fallbackError = nil;
                if (_fileType == LMFileTypeOther) {
                    [[NSFileManager defaultManager] trashItemAtURL:[NSURL fileURLWithPath:item.path]
                                                  resultingItemURL:nil
                                                             error:&fallbackError];
                } else {
                    [[NSFileManager defaultManager] removeItemAtPath:item.path error:&fallbackError];
                }
                if ([self isFileExist:item.path]) {
                    deleteSucceeded = NO;
                    NSLog(@"%s [WARN] failed to delete item at path: %@, error: %@", __FUNCTION__, item.path, fallbackError);
                }
            }
        }

        if (deleteSucceeded) {
            // 清理用户偏好设置 plist 后同步刷新 cfprefsd 内存缓存，防止系统回写复活
            if (item.type == LMFileTypePreference) {
                [self flushPreferenceCacheForPath:item.path];
            }
            [removedObjects addObject:item];
            item.isDeleted = YES;
        }

        if (itemDeletedHandler) {
            itemDeletedHandler(item);
        }
    }

    for (LMFileItem *removedItem in removedObjects) {
        [self removeItem:removedItem];
    }
}

- (void)cleanDeletedItem {
    @synchronized (self) {
        NSMutableArray *delectedItem = [NSMutableArray array];
        for (LMFileItem *item in _fileItems) {
            if (item.isDeleted) {
                [delectedItem addObject:item];
            }
        }
        [_fileItems removeObjectsInArray:delectedItem];
    }
}

// 使用 lstat 判断路径是否存在，避免 fileExistsAtPath 漏掉悬空软链接
- (BOOL)isFileExist:(NSString *)path {
    if (path.length == 0) {
        return NO;
    }
    struct stat st;
    return lstat([path fileSystemRepresentation], &st) == 0;
}

- (void)runTaskAtPath:(NSString *)launchPath arguments:(NSArray<NSString *> *)arguments {
    if (launchPath.length == 0) {
        return;
    }
    @try {
        NSTask *task = [[NSTask alloc] init];
        task.launchPath = launchPath;
        task.arguments = arguments ?: @[];
        task.standardOutput = [NSFileHandle fileHandleWithNullDevice];
        task.standardError = [NSFileHandle fileHandleWithNullDevice];
        [task launch];
        [task waitUntilExit];
    } @catch (NSException *exception) {
        NSLog(@"%s task failed (%@ %@): %@", __FUNCTION__, launchPath, arguments, exception);
    }
}

- (void)flushPreferenceCacheForPath:(NSString *)plistPath {
    if (plistPath.length == 0 || ![[plistPath pathExtension].lowercaseString isEqualToString:@"plist"]) {
        return;
    }
    NSString *userPrefsRoot = [@"~/Library/Preferences" stringByExpandingTildeInPath];
    NSString *byHostRoot = [userPrefsRoot stringByAppendingPathComponent:@"ByHost"];
    BOOL isByHost = [plistPath hasPrefix:[byHostRoot stringByAppendingString:@"/"]];
    BOOL isUserPref = [plistPath hasPrefix:[userPrefsRoot stringByAppendingString:@"/"]];
    if (!isUserPref) {
        return;
    }

    NSString *fileName = [plistPath lastPathComponent];
    NSString *domain = [fileName stringByDeletingPathExtension];
    if (isByHost) {
        // ByHost 文件命名格式通常为 <domain>.<HostUUID>.plist
        NSString *stripped = [domain stringByDeletingPathExtension];
        if (stripped.length > 0) {
            domain = stripped;
        }
    }

    NSString *lowerDomain = [domain lowercaseString];
    if (domain.length == 0
        || [lowerDomain hasPrefix:@"com.apple."]
        || [lowerDomain isEqualToString:@".globalpreferences"]
        || [domain containsString:@"/"]) {
        return;
    }

    if (isByHost) {
        [self runTaskAtPath:@"/usr/bin/defaults" arguments:@[@"-currentHost", @"delete", domain]];
    } else {
        [self runTaskAtPath:@"/usr/bin/defaults" arguments:@[@"delete", domain]];
    }
}


- (void)uninstallKextItemWithBunldId:(LMFileItem *)fileItem {
    NSLog(@"%s, %@", __FUNCTION__, fileItem);
    [[McCoreFunction shareCoreFuction] uninstallKextWithBundleId:fileItem.path];
}

- (void)uninstallKextItemWithPath:(LMFileItem *)fileItem {
    NSLog(@"%s, %@", __FUNCTION__, fileItem);
    [[McCoreFunction shareCoreFuction] uninstallKextWithPath:fileItem.path];
}

- (void)removeLoginItemBy:(LMFileItem *)fileItem {
    NSLog(@"%s, %@", __FUNCTION__, fileItem);
    [LoginItemManager removeLoginItemsByName:fileItem.path];
}

- (BOOL)removeLoginItemByTerminal:(NSString *)loginItemName {
    NSLog(@"%s remove loginItem:%@ by NSAppleScript", __FUNCTION__, loginItemName);

    NSString *removeCmd = [NSString stringWithFormat:@"tell application \"System Events\" to delete every login item whose name is \"%@\"", loginItemName];
    NSLog(@"%s: exec cmd str is %@", __func__, removeCmd);
    NSAppleScript *scriptObject = [[NSAppleScript alloc] initWithSource:removeCmd];
    NSDictionary *error = nil;
    NSAppleEventDescriptor *output = [scriptObject executeAndReturnError:&error];
    NSLog(@"%s execute result is %@", __func__, error == nil ? @"success" : @"fail");
    if (error) {
        NSLog(@"applescript error is = %@", error);
        return false;
    } else {
        NSLog(@"applescript output is = %@", output.stringValue);
        return true;
    }
}

- (void)signalKillItem:(LMFileItem *)fileItem {
    NSLog(@"%s, %@", __FUNCTION__, fileItem);
}


// 卸载 LaunchAgent / LaunchDaemon（使用 NSTask 避免空格与命令注入问题，并兼容现代 macOS bootout）
- (void)launchUnloadItem:(LMFileItem *)fileItem {
    NSLog(@"%s, %@", __FUNCTION__, fileItem);
    if (![[[fileItem.path pathExtension] lowercaseString] isEqualToString:@"plist"]) {
        return;
    }

    NSString *domainTarget = [NSString stringWithFormat:@"gui/%u", getuid()];
    NSDictionary *plistDict = [NSDictionary dictionaryWithContentsOfFile:fileItem.path];
    NSString *label = [plistDict[@"Label"] isKindOfClass:[NSString class]] ? plistDict[@"Label"] : nil;

    // 优先通过现代 launchctl bootout 卸载，再用 unload -w 兜底
    [self runTaskAtPath:@"/bin/launchctl" arguments:@[@"bootout", domainTarget, fileItem.path]];
    [self runTaskAtPath:@"/bin/launchctl" arguments:@[@"unload", @"-w", fileItem.path]];
    if (label.length > 0 && ![label.lowercaseString hasPrefix:@"com.apple."]) {
        [self runTaskAtPath:@"/bin/launchctl" arguments:@[@"remove", label]];
    }

    // 系统级目录需要通过 Daemon 执行 root 权限卸载
    if ([fileItem.path hasPrefix:@"/Library/"]) {
        [[McCoreFunction shareCoreFuction] unInstallPlist:fileItem.path];
    }
}


- (id)copyWithZone:(NSZone *)zone {
    LMFileGroup *model = [[LMFileGroup allocWithZone:zone] init];
    model->_fileType = _fileType;
    @synchronized (self) {
        model->_totalSize = _totalSize;
        model->_fileItems = [_fileItems mutableCopy];
    }
    return model;
}

@end
