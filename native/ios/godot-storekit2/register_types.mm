#include "register_types.h"
#include "godot-storekit2.h"
#include "core/object/class_db.h"
#import "drivers/apple_embedded/godot_app_delegate.h"

// Only forward the exact scheme bundled by attach.rb. The listener exists only
// after the player has requested Google sign-in. Never log the incoming URL.
@interface PFSignInService : NSObject <UIApplicationDelegate, UIWindowSceneDelegate>
@end
@implementation PFSignInService
- (BOOL)forward:(NSURL *)url {
    NSString *scheme = [[NSBundle mainBundle] objectForInfoDictionaryKey:@"PFGoogleRedirectScheme"];
    if (!scheme.length || ![url.scheme isEqualToString:scheme]) return NO;
    [[NSNotificationCenter defaultCenter] postNotificationName:@"PFGoogleCallback" object:url];
    return YES;
}
- (BOOL)application:(UIApplication *)app openURL:(NSURL *)url
            options:(NSDictionary<UIApplicationOpenURLOptionsKey,id> *)options {
    return [self forward:url];
}
- (void)scene:(UIScene *)scene openURLContexts:(NSSet<UIOpenURLContext *> *)contexts {
    for (UIOpenURLContext *item in contexts) {
        if ([self forward:item.URL]) break;
    }
}
@end

void register_godot_storekit2_types() {
    GDREGISTER_CLASS(PunchFactoryMobile);
    static dispatch_once_t once;
    dispatch_once(&once, ^{ [GDTApplicationDelegate addService:[PFSignInService new]]; });
}
void unregister_godot_storekit2_types() {}
