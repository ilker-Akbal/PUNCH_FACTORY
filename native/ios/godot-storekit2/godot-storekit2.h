#pragma once
#include "core/object/ref_counted.h"
@class PunchFactoryProxy;
class PunchFactoryMobile : public RefCounted {
    GDCLASS(PunchFactoryMobile, RefCounted)
    PunchFactoryProxy *proxy;
    static void _bind_methods();
public:
    void start(String config);
    void action(String json);
    void reconcile();
    void restore();
    void purchase(String sku);
    void finish(String id);
    void privacy_options();
    void load_rewarded();
    void show_rewarded(String operation);
    PunchFactoryMobile();
    ~PunchFactoryMobile();
};
