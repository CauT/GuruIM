#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

/// Registers one sink and safely replaces its handler. Install before RimeSetup.
/// No native severity is allowed to create files.
/// The handler runs under glog's lock: enqueue only; never call back into RIME.
@interface IRimeLogCapture : NSObject
+ (void)installHandler:(void (^)(NSInteger severity, NSString *message))handler;
+ (void)disableFileLogging;
@end

NS_ASSUME_NONNULL_END
