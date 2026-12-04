//
//  LMSearchPath.h
//  CleanerUninstaller
//
//  
//  Copyright © 2019 Tencent. All rights reserved.
//

#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

@interface LMSearchPath : NSObject
+ (NSArray<NSString *> *)supportPaths;
+ (NSArray<NSString *> *)cachesPaths;
+ (NSArray<NSString *> *)preferencesPaths;
+ (NSArray<NSString *> *)statePaths;
+ (NSArray<NSString *> *)recentDocumentPaths;
+ (NSArray<NSString *> *)crashReportPaths;
+ (NSArray<NSString *> *)logPaths;
+ (NSArray<NSString *> *)sandboxsPaths;
+ (NSArray<NSString *> *)groupContainerPaths;
+ (NSArray<NSString *> *)applicationScriptsPaths;
+ (NSArray<NSString *> *)daemonPaths;
+ (NSArray<NSString *> *)privilegedHelperPaths;
+ (NSArray<NSString *> *)preferencePanePaths;
+ (NSArray<NSString *> *)otherPaths;
// 受保护的 /Library 与 ~/Library 一级子目录名（小写无空格），防止搜索 Others 时误匹配系统目录
+ (NSSet<NSString *> *)protectedLibrarySubdirNames;
@end

NS_ASSUME_NONNULL_END
