#import "PowerUIBridge.h"
#import <dlfcn.h>

NSErrorDomain const CLBridgeErrorDomain = @"ChargeLimit.Bridge";

@protocol CLSmartChargeClient
- (id)initWithClientName:(NSString *)name;
- (BOOL)isMCLSupported;
- (NSArray<NSNumber *> *)availableChargeLimitsWithError:(NSError **)error;
- (unsigned char)getMCLLimitWithError:(NSError **)error;
- (NSUInteger)isMCLCurrentlyEnabled:(NSError **)error;
- (BOOL)setMCLLimit:(unsigned char)limit error:(NSError **)error;
- (BOOL)disableMCL:(NSError **)error;
- (BOOL)temporarilyDisableMCL:(NSError **)error;
@end

static NSError *CLError(NSInteger code, NSString *message) {
    return [NSError errorWithDomain:CLBridgeErrorDomain code:code
                           userInfo:@{NSLocalizedDescriptionKey: message}];
}

@implementation CLPowerUIBridge {
    id<CLSmartChargeClient> _client;
}

- (instancetype)initWithClientName:(NSString *)name error:(NSError **)error {
    if (!(self = [super init])) return nil;
    dlopen("/System/Library/PrivateFrameworks/PowerUI.framework/PowerUI", RTLD_NOW);
    Class cls = NSClassFromString(@"PowerUISmartChargeClient");
    SEL required[] = {
        @selector(initWithClientName:), @selector(isMCLSupported),
        @selector(availableChargeLimitsWithError:), @selector(getMCLLimitWithError:),
        @selector(isMCLCurrentlyEnabled:), @selector(setMCLLimit:error:),
        @selector(disableMCL:), @selector(temporarilyDisableMCL:),
    };
    for (size_t i = 0; i < sizeof(required) / sizeof(required[0]); i++) {
        if (![cls instancesRespondToSelector:required[i]]) {
            if (error) *error = CLError(1, @"Bu macOS versiyasında native şarj limiti tapılmadı.");
            return nil;
        }
    }
    _client = [(id<CLSmartChargeClient>)[cls alloc] initWithClientName:name];
    if (!_client || ![_client isMCLSupported]) {
        if (error) *error = CLError(2, @"Bu Mac native şarj limitini dəstəkləmir.");
        return nil;
    }
    return self;
}

- (NSArray<NSNumber *> *)availableLimitsWithError:(NSError **)error {
    NSError *e = nil;
    NSArray *limits = [_client availableChargeLimitsWithError:&e];
    if (!limits || e) {
        if (error) *error = e ?: CLError(3, @"Mümkün limitlər oxunmadı.");
        return nil;
    }
    return limits;
}

- (NSNumber *)limitWithError:(NSError **)error {
    NSError *e = nil;
    unsigned char limit = [_client getMCLLimitWithError:&e];
    if (e) { if (error) *error = e; return nil; }
    return @(limit);
}

- (NSNumber *)stateWithError:(NSError **)error {
    NSError *e = nil;
    NSUInteger state = [_client isMCLCurrentlyEnabled:&e];
    if (e) { if (error) *error = e; return nil; }
    return @(state);
}

- (BOOL)finish:(BOOL)ok inner:(NSError *)inner error:(NSError **)error {
    if (!ok && error) *error = inner ?: CLError(4, @"macOS əmri rədd etdi.");
    return ok;
}

- (BOOL)setLimit:(uint8_t)limit error:(NSError **)error {
    NSError *e = nil;
    BOOL ok = [_client setMCLLimit:limit error:&e];
    return [self finish:ok inner:e error:error];
}

- (BOOL)turnOffWithError:(NSError **)error {
    NSError *e = nil;
    BOOL ok = [_client disableMCL:&e];
    return [self finish:ok inner:e error:error];
}

- (BOOL)pauseWithError:(NSError **)error {
    NSError *e = nil;
    BOOL ok = [_client temporarilyDisableMCL:&e];
    return [self finish:ok inner:e error:error];
}
@end
