//
// 
// Copyright (c) 2019 Tencent. All rights reserved.
//

#import "PkgUninstallManager.h"
#import <QMCoreFunction/QMShellExcuteHelper.h>


static NSArray<NSString *> *notSystemPkgList = nil;

@implementation PkgUninstallManager {

}

+ (instancetype)shared {
    static dispatch_once_t once;
    static PkgUninstallManager *manager = nil;
    dispatch_once(&once, ^{
        manager = [[PkgUninstallManager alloc] init];
    });

    return manager;
}


- (PkgUninstallProvider *)getProviderWithAppBundleId:(NSString *)appBundleId {
    if (!appBundleId || appBundleId.length == 0) {
        return nil;
    }

    if ([appBundleId isEqualToString:@"com.paragon-software.ntfs.fsapp"]) {
        // ntfs
        // 注意: NTFS 自带卸载工具. 需要 root权限执行: 目录:
        // /Library/Application Support/Paragon Software/com.paragon-software.ntfs.uninstall
        NSString *pkgBundleId = @"com.paragon-software.pkg.ntfs";
        NSString *keyWord = @"ntfs";
        return [[PkgUninstallProvider alloc] initWithPkgBundleId:pkgBundleId withKeyWording:keyWord];
    }
    
    // Bee cut
    if ([appBundleId isEqualToString:@"com.apowersoft.BeeCut-mac"]) {
        // 现在看 Bee cut 没有额外的残留文件 需要用到pkg 卸载. 现只用来清理 pkg 注册信息
        NSString *pkgBundleId = @"MacBeeCut.apowersoft.com";
        NSString *keyWord = @"BeeCut";
        return [[PkgUninstallProvider alloc] initWithPkgBundleId:pkgBundleId withKeyWording:keyWord];
    }
    
    if ([appBundleId isEqualToString:@"com.cisco.anyconnect.gui"]) {
        NSString *pkgBundleId = @"com.cisco.pkg.anyconnect.vpn";
        NSString *keyWord = @"cisco";
        return [[PkgUninstallProvider alloc] initWithPkgBundleId:pkgBundleId withKeyWording:keyWord];
    }

    // 动态匹配 pkgutil --pkgs 收据列表（安全守卫：排除系统/自身及短无点号 ID）
    NSString *lowerBundleId = [appBundleId lowercaseString];
    if (lowerBundleId.length < 4 || ![lowerBundleId containsString:@"."]
        || [lowerBundleId hasPrefix:@"com.apple."]
        || [lowerBundleId hasPrefix:@"com.cleaner."]) {
        return nil;
    }

    NSArray<NSString *> *pkgs = [PkgUninstallManager pkgList];
    if (pkgs.count == 0) {
        return nil;
    }

    NSString *exactMatch = nil;
    NSString *prefixMatch = nil;
    NSString *bundlePrefix = [lowerBundleId stringByAppendingString:@"."];
    NSArray<NSString *> *segments = [lowerBundleId componentsSeparatedByString:@"."];
    BOOL allowPrefixMatch = (segments.count >= 3);

    for (NSString *pkgId in pkgs) {
        if (pkgId.length == 0) {
            continue;
        }
        NSString *lowerPkg = [pkgId lowercaseString];
        if ([lowerPkg isEqualToString:lowerBundleId]) {
            exactMatch = pkgId;
            break;
        }
        if (allowPrefixMatch && !prefixMatch && [lowerPkg hasPrefix:bundlePrefix]) {
            prefixMatch = pkgId;
        }
    }

    NSString *matchedPkgId = exactMatch ?: prefixMatch;
    if (matchedPkgId) {
        return [[PkgUninstallProvider alloc] initWithPkgBundleId:matchedPkgId withKeyWording:nil];
    }

    return nil;
}


// pkgutil --pkgs
// 一次整体扫描只执行一次
+ (NSArray<NSString *> *)pkgList {
    @synchronized (self) {
        return [notSystemPkgList copy];
    }
}


+ (void)searchAllPkgList {
    NSString *pkgListCmd = @"pkgutil --pkgs";
    NSString *resultList = [QMShellExcuteHelper excuteCmd:pkgListCmd];

    NSMutableArray *notSystemPkgs = [NSMutableArray array];
    if (resultList && resultList.length > 0) {
        NSArray<NSString *> *list = [resultList componentsSeparatedByString:@"\n"];
        BOOL isSuccess = FALSE;
        for (NSString *item in list) {
            if (item.length == 0) {
                continue;
            }
            if ([item hasPrefix:@"com.apple."]) {  // pkgList 一定有系统的 package
                isSuccess = YES;
            } else {
                [notSystemPkgs addObject:item];
            }
        }

        if (isSuccess) {
            @synchronized (self) {
                notSystemPkgList = [notSystemPkgs copy];
            }
        }
    }
}


// 每次清理完成,清理 pkg list等,防止 pkg 信息更新.
+ (void)clearAfterFinish {
    @synchronized (self) {
        notSystemPkgList = nil;
    }
}


@end
