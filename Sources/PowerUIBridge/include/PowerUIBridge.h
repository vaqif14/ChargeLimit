#import <Foundation/Foundation.h>

NS_ASSUME_NONNULL_BEGIN

extern NSErrorDomain const CLBridgeErrorDomain;

/// Thin wrapper around the private PowerUISmartChargeClient class, the client
/// System Settings uses for "Charge Limit". Loaded at runtime; every selector is
/// checked first, so an incompatible macOS yields an error and not a crash.
@interface CLPowerUIBridge : NSObject
/// Returns nil when this macOS or Mac has no native charge limit.
- (nullable instancetype)initWithClientName:(NSString *)name error:(NSError **)error NS_DESIGNATED_INITIALIZER;
- (instancetype)init NS_UNAVAILABLE;
+ (instancetype)new NS_UNAVAILABLE;
- (nullable NSArray<NSNumber *> *)availableLimitsWithError:(NSError **)error;
- (nullable NSNumber *)limitWithError:(NSError **)error;
/// 0 = off, 1 = on, 3 = paused until the next day (values observed on macOS 27.2).
- (nullable NSNumber *)stateWithError:(NSError **)error;
- (BOOL)setLimit:(uint8_t)limit error:(NSError **)error;
- (BOOL)turnOffWithError:(NSError **)error;
- (BOOL)pauseWithError:(NSError **)error;
@end

NS_ASSUME_NONNULL_END
