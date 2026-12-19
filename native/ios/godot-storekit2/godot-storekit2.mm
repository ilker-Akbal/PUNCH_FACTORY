#import <AuthenticationServices/AuthenticationServices.h>
#import <GoogleMobileAds/GoogleMobileAds.h>
#include "godot-storekit2.h"
#include "core/object/class_db.h"
#import "godot_storekit2-Swift.h"
static NSString *ns(const String &s) { return [NSString stringWithUTF8String:s.utf8().get_data()]; }
void PunchFactoryMobile::_bind_methods() {
    ClassDB::bind_method(D_METHOD("action","json"),&PunchFactoryMobile::action);
    ClassDB::bind_method(D_METHOD("start","configuration"),&PunchFactoryMobile::start);
    ClassDB::bind_method(D_METHOD("reconcile"),&PunchFactoryMobile::reconcile);
    ClassDB::bind_method(D_METHOD("restore"),&PunchFactoryMobile::restore);
    ClassDB::bind_method(D_METHOD("purchase","sku"),&PunchFactoryMobile::purchase);
    ClassDB::bind_method(D_METHOD("finish","id"),&PunchFactoryMobile::finish);
    ClassDB::bind_method(D_METHOD("privacy_options"),&PunchFactoryMobile::privacy_options);
    ClassDB::bind_method(D_METHOD("load_rewarded"),&PunchFactoryMobile::load_rewarded);
    ClassDB::bind_method(D_METHOD("show_rewarded","operation"),&PunchFactoryMobile::show_rewarded);
    ADD_SIGNAL(MethodInfo("mobile_event",PropertyInfo(Variant::STRING,"encoded")));
}
PunchFactoryMobile::PunchFactoryMobile() {
    proxy=[[PunchFactoryProxy alloc] init];
    ObjectID instance=get_instance_id();
    proxy.callback=^(NSString *message) {
        Object *owner=ObjectDB::get_instance(instance);
        if(owner) owner->call_deferred("emit_signal","mobile_event",String::utf8(message.UTF8String));
    };
}
PunchFactoryMobile::~PunchFactoryMobile() { PunchFactoryProxy *p=proxy;dispatch_async(dispatch_get_main_queue(),^{[p shutdown];}); }
void PunchFactoryMobile::start(String config) { NSString *v=ns(config);PunchFactoryProxy *p=proxy;dispatch_async(dispatch_get_main_queue(),^{[p start:v];}); }
void PunchFactoryMobile::finish(String id) { NSString *v=ns(id);PunchFactoryProxy *p=proxy;dispatch_async(dispatch_get_main_queue(),^{[p finish:v];}); }
void PunchFactoryMobile::show_rewarded(String id) { NSString *v=ns(id);PunchFactoryProxy *p=proxy;dispatch_async(dispatch_get_main_queue(),^{[p showRewarded:v];}); }
void PunchFactoryMobile::action(String json) { NSString *v=ns(json); PunchFactoryProxy *p=proxy;dispatch_async(dispatch_get_main_queue(),^{[p action:v];}); }
void PunchFactoryMobile::reconcile() { PunchFactoryProxy *p=proxy;dispatch_async(dispatch_get_main_queue(),^{[p reconcile];}); }
void PunchFactoryMobile::restore() { PunchFactoryProxy *p=proxy;dispatch_async(dispatch_get_main_queue(),^{[p restore];}); }
void PunchFactoryMobile::purchase(String sku) { NSString *v=ns(sku); PunchFactoryProxy *p=proxy;dispatch_async(dispatch_get_main_queue(),^{[p purchase:v];}); }
void PunchFactoryMobile::privacy_options() { PunchFactoryProxy *p=proxy;dispatch_async(dispatch_get_main_queue(),^{[p privacyOptions];}); }
void PunchFactoryMobile::load_rewarded() { PunchFactoryProxy *p=proxy;dispatch_async(dispatch_get_main_queue(),^{[p loadRewarded];}); }
