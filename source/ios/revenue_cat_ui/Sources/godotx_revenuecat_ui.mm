#import "godotx_revenuecat.h"
#import "godotx_revenuecat_paywall_delegate.h"
#import <Foundation/Foundation.h>
#import <UIKit/UIKit.h>

@import RevenueCat;
@import RevenueCatUI;

static GodotxRevenueCatPaywallDelegate *pw_delegate = nullptr;

static Dictionary godotx_paywall_result_dict(const String &status, const String &reason, int entitlements) {
    Dictionary out;
    out["status"] = status;
    out["reason"] = reason;
    out["entitlements"] = entitlements;
    return out;
}

static void godotx_emit_paywall_result(const String &status, const String &reason, int entitlements) {
    GodotxRevenueCat *singleton = GodotxRevenueCat::get_singleton();
    if (singleton) {
        singleton->emit_signal("paywall_result", godotx_paywall_result_dict(status, reason, entitlements));
    }
}

static UIViewController *godotx_revenuecat_get_root_view_controller() {
    UIWindow *keyWindow = nil;

    for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
        if (scene.activationState == UISceneActivationStateForegroundActive &&
            [scene isKindOfClass:[UIWindowScene class]]) {
            UIWindowScene *ws = (UIWindowScene *)scene;
            for (UIWindow *w in ws.windows) if (w.isKeyWindow) keyWindow = w;
        }
    }

    if (!keyWindow) {
        for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
            if ([scene isKindOfClass:[UIWindowScene class]]) {
                UIWindowScene *ws = (UIWindowScene *)scene;
                if (ws.windows.count > 0) keyWindow = ws.windows.firstObject;
            }
        }
    }

    UIViewController *root = keyWindow.rootViewController;
    while (root.presentedViewController) root = root.presentedViewController;
    return root;
}

static void godotx_revenuecat_ui_present_offering(RCOffering *off) {
    dispatch_async(dispatch_get_main_queue(), ^{
        UIViewController *root = godotx_revenuecat_get_root_view_controller();

        if (!root) {
            godotx_emit_paywall_result("error", "no_root", 0);
            return;
        }

        RCPaywallViewController *pw = [[RCPaywallViewController alloc] initWithOffering:off displayCloseButton:YES shouldBlockTouchEvents:NO dismissRequestedHandler:nil];

        if (pw_delegate == nullptr) {
            pw_delegate = [GodotxRevenueCatPaywallDelegate new];
        }

        pw.delegate = pw_delegate;

        [root presentViewController:pw animated:YES completion:nil];
    });
}

static void godotx_revenuecat_ui_present_paywall(const char *offering_id) {
    String offering = offering_id ? String::utf8(offering_id) : String();
    NSString *oid = offering.is_empty() ? nil : @(offering.utf8().get_data());

    RCOfferings *cached = godotx_revenuecat_fresh_offerings();
    if (cached) {
        RCOffering *off = oid ? cached.all[oid] : cached.current;
        if (!off) {
            godotx_emit_paywall_result("error", "offering_not_found", 0);
            return;
        }
        godotx_revenuecat_ui_present_offering(off);
        return;
    }

    [[RCPurchases sharedPurchases] getOfferingsWithCompletion:^(RCOfferings *offers, NSError *error) {
        if (error || !offers) {
            dispatch_async(dispatch_get_main_queue(), ^{
                godotx_emit_paywall_result("error", "fetch_error", 0);
            });
            return;
        }

        RCOffering *off = oid ? offers.all[oid] : offers.current;

        if (!off) {
            dispatch_async(dispatch_get_main_queue(), ^{
                godotx_emit_paywall_result("error", "offering_not_found", 0);
            });
            return;
        }

        godotx_revenuecat_ui_present_offering(off);
    }];
}

void initialize_godotx_revenuecat_ui_module() {
    godotx_revenuecat_set_paywall_presenter(godotx_revenuecat_ui_present_paywall);
}

void uninitialize_godotx_revenuecat_ui_module() {
    godotx_revenuecat_set_paywall_presenter(nullptr);
    pw_delegate = nullptr;
}
