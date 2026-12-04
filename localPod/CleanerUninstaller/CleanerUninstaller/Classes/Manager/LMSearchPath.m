//
//  LMSearchPath.m
//  CleanerUninstaller
//
//  
//  Copyright © 2019 Tencent. All rights reserved.
//

#import "LMSearchPath.h"

@implementation LMSearchPath

+ (NSArray<NSString *> *)supportPaths {
    return @[
        @"/Library/Application Support",
        [@"~/Library/Application Support" stringByExpandingTildeInPath]
    ];
}

+ (NSArray<NSString *> *)cachesPaths {
    NSString *tempPathT = NSTemporaryDirectory();
    NSString *tempPathC = [[tempPathT stringByDeletingLastPathComponent] stringByAppendingPathComponent:@"C"];
    NSMutableArray<NSString *> *paths = [NSMutableArray arrayWithObjects:
        @"/Library/Caches",
        [@"~/Library/Caches" stringByExpandingTildeInPath],
        // macOS 12+ HTTP/Cookie 存储、旧版 Cookies、WebKit 站点缓存与后台下载缓存
        [@"~/Library/HTTPStorages" stringByExpandingTildeInPath],
        [@"~/Library/Cookies" stringByExpandingTildeInPath],
        [@"~/Library/WebKit" stringByExpandingTildeInPath],
        [@"~/Library/Caches/com.apple.nsurlsessiond/Downloads" stringByExpandingTildeInPath],
        nil];
    if (tempPathT.length > 0) {
        [paths addObject:tempPathT];
    }
    if (tempPathC.length > 0) {
        [paths addObject:tempPathC];
    }
    return [paths copy];
}

+ (NSArray<NSString *> *)preferencesPaths {
    return @[
        @"/Library/Preferences",
        [@"~/Library/Preferences" stringByExpandingTildeInPath],
        // 主机专属偏好设置与 iCloud 同步偏好设置
        [@"~/Library/Preferences/ByHost" stringByExpandingTildeInPath],
        [@"~/Library/SyncedPreferences" stringByExpandingTildeInPath]
    ];
}

+ (NSArray<NSString *> *)statePaths {
    return @[
        [@"~/Library/Saved Application State" stringByExpandingTildeInPath]
    ];
}

+ (NSArray<NSString *> *)recentDocumentPaths {
    return @[
        [@"~/Library/Application Support/com.apple.sharedfilelist/com.apple.LSSharedFileList.ApplicationRecentDocuments" stringByExpandingTildeInPath]
    ];
}

+ (NSArray<NSString *> *)crashReportPaths {
    return @[
        @"/Library/Application Support/CrashReporter",
        @"/Library/Logs/DiagnosticReports",
        [@"~/Library/Application Support/CrashReporter" stringByExpandingTildeInPath],
        [@"~/Library/Logs/DiagnosticReports" stringByExpandingTildeInPath]
    ];
}

+ (NSArray<NSString *> *)logPaths {
    return @[
        @"/Library/Logs",
        [@"~/Library/Logs" stringByExpandingTildeInPath]
    ];
}

+ (NSArray<NSString *> *)sandboxsPaths {
    return @[
        [@"~/Library/Containers" stringByExpandingTildeInPath]
    ];
}

+ (NSArray<NSString *> *)groupContainerPaths {
    return @[
        [@"~/Library/Group Containers" stringByExpandingTildeInPath]
    ];
}

+ (NSArray<NSString *> *)applicationScriptsPaths {
    return @[
        [@"~/Library/Application Scripts" stringByExpandingTildeInPath]
    ];
}

+ (NSArray<NSString *> *)daemonPaths {
    return @[
        @"/Library/LaunchAgents",
        @"/Library/LaunchDaemons",
        @"/Library/StartupItems",
        [@"~/Library/LaunchAgents" stringByExpandingTildeInPath],
        [@"~/Library/LaunchDaemons" stringByExpandingTildeInPath]
    ];
}

+ (NSArray<NSString *> *)privilegedHelperPaths {
    return @[
        @"/Library/PrivilegedHelperTools"
    ];
}

+ (NSArray<NSString *> *)preferencePanePaths {
    return @[
        @"/Library/PreferencePanes",
        [@"~/Library/PreferencePanes" stringByExpandingTildeInPath]
    ];
}

+ (NSArray<NSString *> *)otherPaths {
    return @[
        @"/Library",
        [@"~/Library" stringByExpandingTildeInPath],
        @"/Users/Shared",
        [@"~/Library/QuickLook" stringByExpandingTildeInPath],
        @"/Library/QuickLook",
        [@"~/Library/Services" stringByExpandingTildeInPath],
        @"/Library/Services",
        [@"~/Library/Input Methods" stringByExpandingTildeInPath],
        @"/Library/Input Methods",
        [@"~/Library/Internet Plug-Ins" stringByExpandingTildeInPath],
        @"/Library/Internet Plug-Ins",
        [@"~/Library/Spotlight" stringByExpandingTildeInPath],
        @"/Library/Spotlight",
        [@"~/Library/Screen Savers" stringByExpandingTildeInPath],
        @"/Library/Screen Savers",
        [@"~/Library/Metadata" stringByExpandingTildeInPath],
        [@"~/.config" stringByExpandingTildeInPath]
    ];
}

+ (NSSet<NSString *> *)protectedLibrarySubdirNames {
    static NSSet<NSString *> *protectedSet = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        protectedSet = [NSSet setWithArray:@[
            @"accounts", @"applicationscripts", @"applicationsupport", @"assistant",
            @"audio", @"autosaveinformation", @"biome", @"caches", @"calendars",
            @"callservices", @"cloudstorage", @"colors", @"colorsync", @"compositions",
            @"contacts", @"containers", @"cookies", @"coredata", @"corefollowup",
            @"daemoncontainers", @"datadeliveryservices", @"desktoppictures", @"developer",
            @"dictionaries", @"documentation", @"extensions", @"favorites", @"fileprovider",
            @"filesystems", @"fonts", @"frameworks", @"gamekit", @"groupcontainers",
            @"homekit", @"httpstorages", @"identityservices", @"inputmethods",
            @"internetplug-ins", @"keyboard", @"keyboardlayouts", @"keyboardservices",
            @"keychains", @"languagemodeling", @"launchagents", @"launchdaemons",
            @"logs", @"mail", @"maps", @"media", @"messages", @"metadata",
            @"mobiledocuments", @"news", @"passes", @"pdfservices", @"perl",
            @"personalizationportrait", @"preferencepanes", @"preferences", @"printers",
            @"privilegedhelpertools", @"pubsub", @"python", @"quicklook", @"receipts",
            @"reminders", @"ruby", @"safari", @"savedapplicationstate", @"screensavers",
            @"scripts", @"security", @"services", @"sharing", @"siri", @"sounds",
            @"speech", @"spelling", @"spotlight", @"startupitems", @"suggestions",
            @"syncedpreferences", @"tips", @"trial", @"updates", @"voices",
            @"webkit", @"workflows"
        ]];
    });
    return protectedSet;
}

@end
