#import "godotx_revenuecat.h"
#import <Foundation/Foundation.h>

@import RevenueCat;

GodotxRevenueCat *GodotxRevenueCat::instance = nullptr;

@class GodotxRevenueCatDelegate;
static GodotxRevenueCatDelegate *s_delegate = nullptr;
static RCCustomerInfo *currentCustomerInfo = nullptr;
static GodotxRevenueCatPaywallPresenter s_paywall_presenter = nullptr;
static RCOfferings *s_cachedOfferings = nullptr;
static NSDate *s_offeringsFetchedAt = nullptr;
static NSMutableDictionary<NSString *, RCStoreProduct *> *s_cachedProducts = nullptr;
static NSDate *s_productsFetchedAt = nullptr;
static Dictionary s_cachedCustomerInfoDict;
static RCCustomerInfo *s_cachedCustomerInfoDictSource = nullptr;
static const NSTimeInterval kGodotxCacheTTL = 300.0;

void godotx_revenuecat_set_paywall_presenter(GodotxRevenueCatPaywallPresenter presenter) {
    s_paywall_presenter = presenter;
}

static bool godotx_cache_fresh(NSDate *fetchedAt) {
    return fetchedAt && [[NSDate date] timeIntervalSinceDate:fetchedAt] < kGodotxCacheTTL;
}

static void godotx_store_offerings(RCOfferings *offers) {
    s_cachedOfferings = offers;
    s_offeringsFetchedAt = offers ? [NSDate date] : nullptr;
    if (!offers) {
        return;
    }
    if (!s_cachedProducts) {
        s_cachedProducts = [NSMutableDictionary dictionary];
    }
    for (NSString *key in offers.all) {
        RCOffering *off = offers.all[key];
        for (RCPackage *pkg in off.availablePackages) {
            if (pkg.storeProduct.productIdentifier) {
                s_cachedProducts[pkg.storeProduct.productIdentifier] = pkg.storeProduct;
            }
        }
    }
    s_productsFetchedAt = [NSDate date];
}

static void godotx_store_products(NSArray<RCStoreProduct *> *products) {
    if (!s_cachedProducts) {
        s_cachedProducts = [NSMutableDictionary dictionary];
    }
    for (RCStoreProduct *product in products) {
        if (product.productIdentifier) {
            s_cachedProducts[product.productIdentifier] = product;
        }
    }
    s_productsFetchedAt = [NSDate date];
}

static RCStoreProduct *godotx_fresh_product(NSString *productId) {
    if (!godotx_cache_fresh(s_productsFetchedAt) || !productId) {
        return nil;
    }
    return s_cachedProducts[productId];
}

RCOfferings *godotx_revenuecat_fresh_offerings(void) {
    return godotx_cache_fresh(s_offeringsFetchedAt) ? s_cachedOfferings : nil;
}

static int64_t godotx_unix(NSDate *date) {
    return date ? (int64_t)date.timeIntervalSince1970 : (int64_t)0;
}

static String godotx_nsstring(NSString *value) {
    return value ? String::utf8(value.UTF8String) : String();
}

static PackedStringArray godotx_string_set(NSSet<NSString *> *set) {
    PackedStringArray ids;
    if (!set) {
        return ids;
    }
    for (NSString *key in set) {
        ids.push_back(godotx_nsstring(key));
    }
    return ids;
}

static String godotx_period_type_name(RCPeriodType type) {
    switch (type) {
        case RCNormal: return "NORMAL";
        case RCIntro: return "INTRO";
        case RCTrial: return "TRIAL";
        case RCPrepaid: return "PREPAID";
        default: return "UNKNOWN";
    }
}

static String godotx_store_name(RCStore store) {
    switch (store) {
        case RCAppStore: return "APP_STORE";
        case RCMacAppStore: return "MAC_APP_STORE";
        case RCPlayStore: return "PLAY_STORE";
        case RCStripe: return "STRIPE";
        case RCPromotional: return "PROMOTIONAL";
        case RCAmazon: return "AMAZON";
        case RCBilling: return "RC_BILLING";
        case RCExternal: return "EXTERNAL";
        case RCPaddle: return "PADDLE";
        case RCTestStore: return "TEST_STORE";
        case RCGalaxy: return "GALAXY";
        case RCRoku: return "ROKU";
        case RCPayPal: return "PAYPAL";
        default: return "UNKNOWN_STORE";
    }
}

static String godotx_ownership_name(RCPurchaseOwnershipType type) {
    switch (type) {
        case RCPurchaseOwnershipTypePurchased: return "PURCHASED";
        case RCPurchaseOwnershipTypeFamilyShared: return "FAMILY_SHARED";
        case RCPurchaseOwnershipTypeAssigned: return "ASSIGNED";
        default: return "UNKNOWN";
    }
}

static String godotx_error_code_name(NSError *error) {
    if (!error) {
        return String();
    }
    if (![error.domain isEqualToString:RCPurchasesErrorCodeDomain]) {
        return String::num_int64(error.code);
    }
    switch ((RCPurchasesErrorCode)error.code) {
        case RCUnknownError: return "UnknownError";
        case RCPurchaseCancelledError: return "PurchaseCancelledError";
        case RCStoreProblemError: return "StoreProblemError";
        case RCPurchaseNotAllowedError: return "PurchaseNotAllowedError";
        case RCPurchaseInvalidError: return "PurchaseInvalidError";
        case RCProductNotAvailableForPurchaseError: return "ProductNotAvailableForPurchaseError";
        case RCProductAlreadyPurchasedError: return "ProductAlreadyPurchasedError";
        case RCReceiptAlreadyInUseError: return "ReceiptAlreadyInUseError";
        case RCInvalidReceiptError: return "InvalidReceiptError";
        case RCMissingReceiptFileError: return "MissingReceiptFileError";
        case RCNetworkError: return "NetworkError";
        case RCInvalidCredentialsError: return "InvalidCredentialsError";
        case RCUnexpectedBackendResponseError: return "UnexpectedBackendResponseError";
        case RCReceiptInUseByOtherSubscriberError: return "ReceiptAlreadyInUseError";
        case RCInvalidAppUserIdError: return "InvalidAppUserIdError";
        case RCOperationAlreadyInProgressForProductError: return "OperationAlreadyInProgressError";
        case RCUnknownBackendError: return "UnknownBackendError";
        case RCInvalidAppleSubscriptionKeyError: return "InvalidAppleSubscriptionKeyError";
        case RCIneligibleError: return "IneligibleError";
        case RCInsufficientPermissionsError: return "InsufficientPermissionsError";
        case RCPaymentPendingError: return "PaymentPendingError";
        case RCInvalidSubscriberAttributesError: return "InvalidSubscriberAttributesError";
        case RCLogOutAnonymousUserError: return "LogOutWithAnonymousUserError";
        case RCConfigurationError: return "ConfigurationError";
        case RCUnsupportedError: return "UnsupportedError";
        case RCEmptySubscriberAttributesError: return "EmptySubscriberAttributesError";
        case RCProductDiscountMissingIdentifierError: return "ProductDiscountMissingIdentifierError";
        case RCProductDiscountMissingSubscriptionGroupIdentifierError: return "ProductDiscountMissingSubscriptionGroupIdentifierError";
        case RCCustomerInfoError: return "CustomerInfoError";
        case RCSystemInfoError: return "SystemInfoError";
        case RCBeginRefundRequestError: return "BeginRefundRequestError";
        case RCProductRequestTimedOut: return "ProductRequestTimedOut";
        case RCAPIEndpointBlocked: return "APIEndpointBlocked";
        case RCInvalidPromotionalOfferError: return "InvalidPromotionalOfferError";
        case RCOfflineConnectionError: return "OfflineConnectionError";
        case RCFeatureNotAvailableInCustomEntitlementsComputationMode: return "FeatureNotAvailableInCustomEntitlementsComputationMode";
        case RCSignatureVerificationFailed: return "SignatureVerificationError";
        case RCFeatureNotSupportedWithStoreKit1: return "FeatureNotSupportedWithStoreKit1";
        case RCInvalidWebPurchaseToken: return "InvalidWebPurchaseToken";
        case RCPurchaseBelongsToOtherUser: return "PurchaseBelongsToOtherUser";
        case RCExpiredWebPurchaseToken: return "ExpiredWebPurchaseToken";
        case RCTestStoreSimulatedPurchaseError: return "TestStoreSimulatedPurchaseError";
        case RCItemNotPurchasedError: return "ItemNotPurchasedError";
        default: return String::num_int64(error.code);
    }
}

static void godotx_put_error(Dictionary &d, NSError *error) {
    d["error"] = error ? godotx_nsstring(error.localizedDescription) : String();
    d["error_code"] = godotx_error_code_name(error);
}

static Dictionary godotx_entitlement_dict(RCEntitlementInfo *e) {
    Dictionary d;
    if (!e) {
        return d;
    }
    d["identifier"] = godotx_nsstring(e.identifier);
    d["is_active"] = (bool)e.isActive;
    d["will_renew"] = (bool)e.willRenew;
    d["period_type"] = godotx_period_type_name(e.periodType);
    d["latest_purchase_date"] = godotx_unix(e.latestPurchaseDate);
    d["original_purchase_date"] = godotx_unix(e.originalPurchaseDate);
    d["expiration_date"] = godotx_unix(e.expirationDate);
    d["store"] = godotx_store_name(e.store);
    d["product_identifier"] = godotx_nsstring(e.productIdentifier);
    d["product_plan_identifier"] = godotx_nsstring(e.productPlanIdentifier);
    d["is_sandbox"] = (bool)e.isSandbox;
    d["unsubscribe_detected_at"] = godotx_unix(e.unsubscribeDetectedAt);
    d["billing_issue_detected_at"] = godotx_unix(e.billingIssueDetectedAt);
    d["ownership_type"] = godotx_ownership_name(e.ownershipType);
    return d;
}

static Dictionary godotx_build_customer_info_dict(RCCustomerInfo *info) {
    Dictionary d;
    d["active_entitlements"] = info ? (int)info.entitlements.active.count : 0;
    PackedStringArray ids;
    Dictionary entitlements;
    if (info) {
        for (NSString *key in info.entitlements.active.allKeys) {
            ids.push_back(godotx_nsstring(key));
        }
        for (NSString *key in info.entitlements.all) {
            entitlements[godotx_nsstring(key)] = godotx_entitlement_dict(info.entitlements.all[key]);
        }
    }
    d["active_ids"] = ids;
    d["entitlements"] = entitlements;
    d["active_subscriptions"] = info ? godotx_string_set(info.activeSubscriptions) : PackedStringArray();
    d["all_purchased_product_identifiers"] = info ? godotx_string_set(info.allPurchasedProductIdentifiers) : PackedStringArray();
    d["latest_expiration_date"] = info ? godotx_unix(info.latestExpirationDate) : (int64_t)0;
    d["first_seen"] = info ? godotx_unix(info.firstSeen) : (int64_t)0;
    d["original_app_user_id"] = info ? godotx_nsstring(info.originalAppUserId) : String();
    d["management_url"] = (info && info.managementURL) ? godotx_nsstring(info.managementURL.absoluteString) : String();
    d["original_purchase_date"] = info ? godotx_unix(info.originalPurchaseDate) : (int64_t)0;
    d["original_application_version"] = info ? godotx_nsstring(info.originalApplicationVersion) : String();

    // Every consumable, non-consumable and non-renewing purchase, with the store's own transaction id
    // (the one purchase_result reports), its purchase date in unix seconds and whether it was a sandbox
    // (TestFlight, Xcode) purchase.
    Array transactions;
    if (info) {
        for (RCNonSubscriptionTransaction *tx in info.nonSubscriptions) {
            Dictionary t;
            t["product_id"] = godotx_nsstring(tx.productIdentifier);
            t["transaction_id"] = godotx_nsstring(tx.storeTransactionIdentifier);
            t["purchase_date"] = godotx_unix(tx.purchaseDate);
            t["is_sandbox"] = (bool)tx.isSandbox;
            transactions.append(t);
        }
    }
    d["transactions"] = transactions;
    d["request_date"] = godotx_unix(info.requestDate);
    NSString *storefront = RCPurchases.isConfigured ? [RCPurchases sharedPurchases].storeFrontCountryCode : nil;
    d["storefront"] = godotx_nsstring(storefront);
    d["error"] = "";
    d["error_code"] = "";
    return d;
}

static Dictionary godotx_customer_info_dict(RCCustomerInfo *info) {
    if (info && info == s_cachedCustomerInfoDictSource) {
        return s_cachedCustomerInfoDict;
    }
    Dictionary d = godotx_build_customer_info_dict(info);
    if (info) {
        s_cachedCustomerInfoDict = d;
        s_cachedCustomerInfoDictSource = info;
    }
    return d;
}

static RCCustomerInfo *godotx_cached_customer_info() {
    if (currentCustomerInfo) {
        return currentCustomerInfo;
    }
    if (RCPurchases.isConfigured) {
        RCCustomerInfo *cached = [RCPurchases sharedPurchases].cachedCustomerInfo;
        if (cached) {
            currentCustomerInfo = cached;
        }
    }
    return currentCustomerInfo;
}

static bool godotx_restore_returned_purchases(RCCustomerInfo *info) {
    if (!info) {
        return false;
    }
    return info.entitlements.active.count > 0
        || info.nonSubscriptions.count > 0
        || info.activeSubscriptions.count > 0
        || info.allPurchasedProductIdentifiers.count > 0;
}

static Dictionary godotx_purchase_result_dict(bool cancelled, RCCustomerInfo *info, NSError *error, const String &product_id, const String &transaction_id, const String &fallback_error, const String &fallback_code) {
    Dictionary d;
    bool is_cancelled = cancelled || (error && [error.domain isEqualToString:RCPurchasesErrorCodeDomain] && error.code == RCPurchaseCancelledError);
    d["cancelled"] = is_cancelled;
    d["active_entitlements"] = info ? (int)info.entitlements.active.count : 0;
    PackedStringArray ids;
    if (info) {
        for (NSString *key in info.entitlements.active.allKeys) {
            ids.push_back(godotx_nsstring(key));
        }
    }
    d["active_ids"] = ids;
    if (is_cancelled) {
        d["error"] = "";
        d["error_code"] = "PurchaseCancelledError";
    } else if (error) {
        godotx_put_error(d, error);
    } else if (!fallback_error.is_empty()) {
        d["error"] = fallback_error;
        d["error_code"] = fallback_code.is_empty() ? fallback_error : fallback_code;
    } else {
        d["error"] = "";
        d["error_code"] = "";
    }
    d["product_id"] = product_id;
    d["transaction_id"] = transaction_id;
    d["customer_info"] = godotx_customer_info_dict(info);
    return d;
}

@interface GodotxRevenueCatDelegate : NSObject <RCPurchasesDelegate>
@end

@implementation GodotxRevenueCatDelegate

- (void)purchases:(RCPurchases *)purchases receivedUpdatedCustomerInfo:(RCCustomerInfo *)info {
    currentCustomerInfo = info;

    dispatch_async(dispatch_get_main_queue(), ^{
        GodotxRevenueCat::get_singleton()->emit_signal("customer_info_changed", godotx_customer_info_dict(info));
    });
}

@end

GodotxRevenueCat *GodotxRevenueCat::get_singleton() {
    return instance;
}

GodotxRevenueCat::GodotxRevenueCat() {
    if (instance != nullptr) {
        ERR_FAIL_MSG("Instance already exists");
    }
    instance = this;
    currentCustomerInfo = nullptr;
}

GodotxRevenueCat::~GodotxRevenueCat() {
    if (instance == this) {
        instance = nullptr;
    }

    currentCustomerInfo = nullptr;
}

void GodotxRevenueCat::_bind_methods() {
    ADD_SIGNAL(MethodInfo("customer_info_changed", PropertyInfo(Variant::DICTIONARY, "data")));
    ADD_SIGNAL(MethodInfo("customer_info", PropertyInfo(Variant::DICTIONARY, "data")));
    ADD_SIGNAL(MethodInfo("purchase_result", PropertyInfo(Variant::DICTIONARY, "data")));
    ADD_SIGNAL(MethodInfo("offerings", PropertyInfo(Variant::DICTIONARY, "data")));
    ADD_SIGNAL(MethodInfo("products", PropertyInfo(Variant::DICTIONARY, "data")));
    ADD_SIGNAL(MethodInfo("login_finished", PropertyInfo(Variant::DICTIONARY, "data")));
    ADD_SIGNAL(MethodInfo("logout_finished", PropertyInfo(Variant::DICTIONARY, "data")));
    ADD_SIGNAL(MethodInfo("subscriber", PropertyInfo(Variant::BOOL, "value")));
    ADD_SIGNAL(MethodInfo("entitlement", PropertyInfo(Variant::STRING, "id"), PropertyInfo(Variant::BOOL, "active")));
    ADD_SIGNAL(MethodInfo("paywall_result", PropertyInfo(Variant::DICTIONARY, "data")));
    ADD_SIGNAL(MethodInfo("restore_finished", PropertyInfo(Variant::DICTIONARY, "data")));
    ADD_SIGNAL(MethodInfo("manage_subscriptions_finished", PropertyInfo(Variant::DICTIONARY, "data")));

    ClassDB::bind_method(D_METHOD("initialize", "api_key", "user_id", "debug"), &GodotxRevenueCat::initialize);
    ClassDB::bind_method(D_METHOD("get_customer_info"), &GodotxRevenueCat::get_customer_info);
    ClassDB::bind_method(D_METHOD("purchase", "product_id"), &GodotxRevenueCat::purchase);
    ClassDB::bind_method(D_METHOD("purchase_package", "offering_id", "package_id"), &GodotxRevenueCat::purchase_package);
    ClassDB::bind_method(D_METHOD("fetch_offerings"), &GodotxRevenueCat::fetch_offerings);
    ClassDB::bind_method(D_METHOD("fetch_products", "ids"), &GodotxRevenueCat::fetch_products);
    ClassDB::bind_method(D_METHOD("login", "user_id"), &GodotxRevenueCat::login);
    ClassDB::bind_method(D_METHOD("logout"), &GodotxRevenueCat::logout);
    ClassDB::bind_method(D_METHOD("is_subscriber"), &GodotxRevenueCat::is_subscriber);
    ClassDB::bind_method(D_METHOD("has_entitlement", "entitlement_id"), &GodotxRevenueCat::has_entitlement);
    ClassDB::bind_method(D_METHOD("present_paywall", "offering_id"), &GodotxRevenueCat::present_paywall);
    ClassDB::bind_method(D_METHOD("check_entitlement", "entitlement_id"), &GodotxRevenueCat::check_entitlement);
    ClassDB::bind_method(D_METHOD("restore_purchases"), &GodotxRevenueCat::restore_purchases);
    ClassDB::bind_method(D_METHOD("show_manage_subscriptions"), &GodotxRevenueCat::show_manage_subscriptions);
    ClassDB::bind_method(D_METHOD("set_attributes", "attributes"), &GodotxRevenueCat::set_attributes);
}

void GodotxRevenueCat::initialize(String api_key, String user_id, bool debug) {
    if (debug) {
        RCPurchases.logLevel = RCLogLevelDebug;
    } else {
        RCPurchases.logLevel = RCLogLevelError;
    }

    NSString *api = @(api_key.utf8().get_data());
    NSString *uid = user_id.is_empty() ? nil : @(user_id.utf8().get_data());

    // Reset before attaching the delegate: RCPurchases delivers its cached CustomerInfo to a new delegate synchronously, so clearing afterwards would discard it.
    currentCustomerInfo = nullptr;

    [RCPurchases configureWithAPIKey:api appUserID:uid];

    if (!s_delegate) {
        s_delegate = [GodotxRevenueCatDelegate new];
    }

    [RCPurchases sharedPurchases].delegate = s_delegate;
    godotx_cached_customer_info();
    get_customer_info();
}

void GodotxRevenueCat::get_customer_info() {
    [[RCPurchases sharedPurchases] getCustomerInfoWithFetchPolicy:RCCacheFetchPolicyCachedOrFetched completion:^(RCCustomerInfo *info, NSError *error) {
        if (info) currentCustomerInfo = info;

        dispatch_async(dispatch_get_main_queue(), ^{
            Dictionary d = godotx_customer_info_dict(info);
            if (error) godotx_put_error(d, error);
            emit_signal("customer_info", d);
        });
    }];
}

static void godotx_purchase_product(RCStoreProduct *product, String pid) {
    [[RCPurchases sharedPurchases] purchaseProduct:product withCompletion:^(RCStoreTransaction *tx, RCCustomerInfo *info, NSError *error, BOOL cancelled) {
        if (info) currentCustomerInfo = info;
        String tid = tx && tx.transactionIdentifier ? godotx_nsstring(tx.transactionIdentifier) : "";

        dispatch_async(dispatch_get_main_queue(), ^{
            GodotxRevenueCat::get_singleton()->emit_signal("purchase_result", godotx_purchase_result_dict(cancelled, info, error, pid, tid, "", ""));
        });
    }];
}

void GodotxRevenueCat::purchase(String pid) {
    NSString *productId = @(pid.utf8().get_data());
    RCStoreProduct *cached = godotx_fresh_product(productId);
    if (cached) {
        godotx_purchase_product(cached, pid);
        return;
    }

    [[RCPurchases sharedPurchases] getProductsWithIdentifiers:@[productId] completion:^(NSArray<RCStoreProduct *> *products) {
        if (products.count == 0) {
            // Official iOS getProducts has no NSError. Ask offerings whether the SDK itself failed.
            RCOfferings *cachedOffers = godotx_revenuecat_fresh_offerings();
            if (cachedOffers) {
                dispatch_async(dispatch_get_main_queue(), ^{
                    emit_signal("purchase_result", godotx_purchase_result_dict(false, godotx_cached_customer_info(), nil, pid, "", "not_found", "not_found"));
                });
                return;
            }
            [[RCPurchases sharedPurchases] getOfferingsWithCompletion:^(RCOfferings *offers, NSError *offerError) {
                if (offers) godotx_store_offerings(offers);
                dispatch_async(dispatch_get_main_queue(), ^{
                    if (offerError) {
                        emit_signal("purchase_result", godotx_purchase_result_dict(false, godotx_cached_customer_info(), offerError, pid, "", "", ""));
                    } else {
                        emit_signal("purchase_result", godotx_purchase_result_dict(false, godotx_cached_customer_info(), nil, pid, "", "not_found", "not_found"));
                    }
                });
            }];
            return;
        }

        godotx_store_products(products);
        godotx_purchase_product(products.firstObject, pid);
    }];
}

// Matches PackageType.name on Android (the Kotlin enum constant name), so package_type is
// the same string on both platforms. Not RCPackage.stringFrom:, which yields "$rc_monthly".
static String godotx_revenuecat_package_type_name(RCPackageType type) {
    switch (type) {
        case RCPackageTypeCustom: return "CUSTOM";
        case RCPackageTypeLifetime: return "LIFETIME";
        case RCPackageTypeAnnual: return "ANNUAL";
        case RCPackageTypeSixMonth: return "SIX_MONTH";
        case RCPackageTypeThreeMonth: return "THREE_MONTH";
        case RCPackageTypeTwoMonth: return "TWO_MONTH";
        case RCPackageTypeMonthly: return "MONTHLY";
        case RCPackageTypeWeekly: return "WEEKLY";
        default: return "UNKNOWN";
    }
}

static Dictionary godotx_revenuecat_product_dict(RCStoreProduct *p) {
    Dictionary o;
    o["id"] = p.productIdentifier ? godotx_nsstring(p.productIdentifier) : "";
    o["title"] = p.localizedTitle ? godotx_nsstring(p.localizedTitle) : "";
    o["description"] = p.localizedDescription ? godotx_nsstring(p.localizedDescription) : "";
    o["price"] = p.localizedPriceString ? godotx_nsstring(p.localizedPriceString) : "";
    o["amount"] = (double)p.price.doubleValue;
    o["currency"] = p.currencyCode ? godotx_nsstring(p.currencyCode) : "";
    return o;
}

static Array godotx_revenuecat_packages_array(NSArray<RCPackage *> *packages) {
    Array arr;
    for (RCPackage *pkg in packages) {
        Dictionary d;
        d["identifier"] = pkg.identifier ? godotx_nsstring(pkg.identifier) : "";
        d["package_type"] = godotx_revenuecat_package_type_name(pkg.packageType);
        d["product"] = godotx_revenuecat_product_dict(pkg.storeProduct);
        arr.append(d);
    }
    return arr;
}

void GodotxRevenueCat::fetch_offerings() {
    [[RCPurchases sharedPurchases] getOfferingsWithCompletion:^(RCOfferings *offers, NSError *error) {
        if (!error && offers) {
            godotx_store_offerings(offers);
        }
        dispatch_async(dispatch_get_main_queue(), ^{
            Dictionary d;
            godotx_put_error(d, error);
            d["identifier"] = "";
            d["packages"] = Array();
            d["offerings"] = Array();

            if (!error && offers) {
                Array all;
                for (NSString *key in offers.all) {
                    RCOffering *off = offers.all[key];
                    Dictionary o;
                    o["identifier"] = off.identifier ? godotx_nsstring(off.identifier) : "";
                    o["packages"] = godotx_revenuecat_packages_array(off.availablePackages);
                    all.append(o);
                }
                d["offerings"] = all;

                if (offers.current) {
                    d["identifier"] = godotx_nsstring(offers.current.identifier);
                    d["packages"] = godotx_revenuecat_packages_array(offers.current.availablePackages);
                }
            }

            emit_signal("offerings", d);
        });
    }];
}

void GodotxRevenueCat::fetch_products(Array ids) {
    NSMutableArray *native = [NSMutableArray array];
    for (int i = 0; i < ids.size(); i++) {
        String s = ids[i];
        [native addObject:@(s.utf8().get_data())];
    }

    [[RCPurchases sharedPurchases] getProductsWithIdentifiers:native completion:^(NSArray<RCStoreProduct *> *products) {
        if (products.count > 0) {
            godotx_store_products(products);
        }
        void (^emit_products)(NSError *) = ^(NSError *fetchError) {
            dispatch_async(dispatch_get_main_queue(), ^{
                Array arr;
                for (RCStoreProduct *p in products) {
                    arr.append(godotx_revenuecat_product_dict(p));
                }

                Dictionary result;
                result["products"] = arr;
                if (fetchError) {
                    godotx_put_error(result, fetchError);
                } else if (arr.size() == 0 && native.count > 0) {
                    result["error"] = "not_found";
                    result["error_code"] = "not_found";
                } else {
                    result["error"] = "";
                    result["error_code"] = "";
                }
                emit_signal("products", result);
            });
        };

        if (products.count == 0 && native.count > 0) {
            RCOfferings *cachedOffers = godotx_revenuecat_fresh_offerings();
            if (cachedOffers) {
                emit_products(nil);
                return;
            }
            [[RCPurchases sharedPurchases] getOfferingsWithCompletion:^(RCOfferings *offers, NSError *offerError) {
                if (offers) godotx_store_offerings(offers);
                emit_products(offerError);
            }];
            return;
        }

        emit_products(nil);
    }];
}

void GodotxRevenueCat::login(String user_id) {
    NSString *uid = @(user_id.utf8().get_data());

    [[RCPurchases sharedPurchases] logIn:uid completion:^(RCCustomerInfo *info, BOOL created, NSError *error) {
        if (info) currentCustomerInfo = info;
        int count = info ? (int)info.entitlements.active.count : 0;
        bool success = error == nil;

        dispatch_async(dispatch_get_main_queue(), ^{
            Dictionary d;
            d["success"] = success;
            d["created"] = created;
            godotx_put_error(d, error);
            d["active_entitlements"] = count;
            d["customer_info"] = godotx_customer_info_dict(info);
            emit_signal("login_finished", d);
        });
    }];
}

void GodotxRevenueCat::logout() {
    [[RCPurchases sharedPurchases] logOutWithCompletion:^(RCCustomerInfo *info, NSError *error) {
        if (info) currentCustomerInfo = info;
        int count = info ? (int)info.entitlements.active.count : 0;
        bool success = error == nil;

        dispatch_async(dispatch_get_main_queue(), ^{
            Dictionary d;
            d["success"] = success;
            godotx_put_error(d, error);
            d["active_entitlements"] = count;
            d["customer_info"] = godotx_customer_info_dict(info);
            emit_signal("logout_finished", d);
        });
    }];
}

void GodotxRevenueCat::is_subscriber() {
    [[RCPurchases sharedPurchases] getCustomerInfoWithFetchPolicy:RCCacheFetchPolicyCachedOrFetched completion:^(RCCustomerInfo *info, NSError *error) {
        if (info) currentCustomerInfo = info;
        bool active = info && info.entitlements.active.count > 0;
        dispatch_async(dispatch_get_main_queue(), ^{
            emit_signal("subscriber", active);
        });
    }];
}

void GodotxRevenueCat::check_entitlement(String entitlement_id) {
    NSString *eid = @(entitlement_id.utf8().get_data());

    [[RCPurchases sharedPurchases] getCustomerInfoWithFetchPolicy:RCCacheFetchPolicyCachedOrFetched completion:^(RCCustomerInfo *info, NSError *error) {
        if (info) currentCustomerInfo = info;
        bool active = false;

        if (info) {
            RCEntitlementInfo *e = info.entitlements[eid];
            if (e && e.isActive) active = true;
        }

        dispatch_async(dispatch_get_main_queue(), ^{
            emit_signal("entitlement", entitlement_id, active);
        });
    }];
}

bool GodotxRevenueCat::has_entitlement(String entitlement_id) {
    RCCustomerInfo *info = godotx_cached_customer_info();
    if (!info) {
        // Official path is getCustomerInfo then isActive. Do not block the Godot thread:
        // start the fetch and answer from the SDK cache on the next call / entitlement signal.
        check_entitlement(entitlement_id);
        return false;
    }

    NSString *eid = @(entitlement_id.utf8().get_data());
    RCEntitlementInfo *ent = info.entitlements[eid];
    return ent && ent.isActive;
}

void GodotxRevenueCat::restore_purchases() {
    [[RCPurchases sharedPurchases] restorePurchasesWithCompletion:^(RCCustomerInfo *info, NSError *error) {
        if (info) currentCustomerInfo = info;

        int count = info ? (int)info.entitlements.active.count : 0;
        bool success = error == nil;
        bool restored = success && godotx_restore_returned_purchases(info);

        dispatch_async(dispatch_get_main_queue(), ^{
            Dictionary d;
            d["success"] = success;
            d["restored"] = restored;
            d["active_entitlements"] = count;
            godotx_put_error(d, error);
            d["customer_info"] = godotx_customer_info_dict(info);
            emit_signal("restore_finished", d);
        });
    }];
}

void GodotxRevenueCat::show_manage_subscriptions() {
    [[RCPurchases sharedPurchases] showManageSubscriptionsWithCompletion:^(NSError *error) {
        bool success = error == nil;

        dispatch_async(dispatch_get_main_queue(), ^{
            Dictionary d;
            d["success"] = success;
            godotx_put_error(d, error);
            emit_signal("manage_subscriptions_finished", d);
        });
    }];
}

void GodotxRevenueCat::set_attributes(Dictionary attributes) {
    NSMutableDictionary<NSString *, NSString *> *native = [NSMutableDictionary dictionary];
    Array keys = attributes.keys();
    for (int i = 0; i < keys.size(); i++) {
        Variant key = keys[i];
        Variant value = attributes.get(key, Variant());
        if (key.get_type() != Variant::STRING || value.get_type() != Variant::STRING) {
            continue;
        }
        String k = key;
        String v = value;
        native[@(k.utf8().get_data())] = @(v.utf8().get_data());
    }
    [[[RCPurchases sharedPurchases] attribution] setAttributes:native];
}

void GodotxRevenueCat::present_paywall(String offering_id) {
    if (s_paywall_presenter == nullptr) {
        Dictionary out;
        out["status"] = "error";
        out["reason"] = "ui_plugin_absent";
        out["entitlements"] = 0;
        emit_signal("paywall_result", out);
        return;
    }
    s_paywall_presenter(offering_id.utf8().get_data());
}

static void godotx_purchase_cached_package(RCOfferings *offers, NSString *oid, NSString *pkg_id) {
    RCOffering *off = oid ? offers.all[oid] : offers.current;

    if (!off) {
        dispatch_async(dispatch_get_main_queue(), ^{
            GodotxRevenueCat::get_singleton()->emit_signal("purchase_result", godotx_purchase_result_dict(false, godotx_cached_customer_info(), nil, "", "", "offering_not_found", "offering_not_found"));
        });
        return;
    }

    RCPackage *pkg = nil;
    for (RCPackage *p in off.availablePackages) {
        if ([p.identifier isEqualToString:pkg_id]) {
            pkg = p;
            break;
        }
    }

    if (!pkg) {
        dispatch_async(dispatch_get_main_queue(), ^{
            GodotxRevenueCat::get_singleton()->emit_signal("purchase_result", godotx_purchase_result_dict(false, godotx_cached_customer_info(), nil, "", "", "package_not_found", "package_not_found"));
        });
        return;
    }

    String pid = pkg.storeProduct.productIdentifier ? godotx_nsstring(pkg.storeProduct.productIdentifier) : "";

    // Purchasing the Package (not a re-resolved product id) is what carries the
    // store-side subscription option that purchase(String) cannot express.
    [[RCPurchases sharedPurchases] purchasePackage:pkg withCompletion:^(RCStoreTransaction *tx, RCCustomerInfo *info, NSError *purchase_error, BOOL cancelled) {
        if (info) currentCustomerInfo = info;
        String tid = tx && tx.transactionIdentifier ? godotx_nsstring(tx.transactionIdentifier) : "";

        dispatch_async(dispatch_get_main_queue(), ^{
            GodotxRevenueCat::get_singleton()->emit_signal("purchase_result", godotx_purchase_result_dict(cancelled, info, purchase_error, pid, tid, "", ""));
        });
    }];
}

void GodotxRevenueCat::purchase_package(String offering_id, String package_id) {
    NSString *oid = offering_id.is_empty() ? nil : @(offering_id.utf8().get_data());
    NSString *pkg_id = @(package_id.utf8().get_data());

    RCOfferings *cached = godotx_revenuecat_fresh_offerings();
    if (cached) {
        godotx_purchase_cached_package(cached, oid, pkg_id);
        return;
    }

    [[RCPurchases sharedPurchases] getOfferingsWithCompletion:^(RCOfferings *offers, NSError *error) {
        if (error || !offers) {
            dispatch_async(dispatch_get_main_queue(), ^{
                if (error) {
                    emit_signal("purchase_result", godotx_purchase_result_dict(false, godotx_cached_customer_info(), error, "", "", "", ""));
                } else {
                    emit_signal("purchase_result", godotx_purchase_result_dict(false, godotx_cached_customer_info(), nil, "", "", "offering_not_found", "offering_not_found"));
                }
            });
            return;
        }

        godotx_store_offerings(offers);
        godotx_purchase_cached_package(offers, oid, pkg_id);
    }];
}
