// iOS counterpart of OneSecondMonetizationPlugin.kt: same singleton name, method names and signals,
// so AdMobAdProvider, ConsentService and AndroidPurchaseProvider run unchanged. Store calls go to one_second_store.swift.
#import <GoogleMobileAds/GoogleMobileAds.h>
#import <UIKit/UIKit.h>
#import <UserMessagingPlatform/UserMessagingPlatform.h>

#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/classes/json.hpp>
#include <godot_cpp/core/class_db.hpp>
#include <godot_cpp/godot.hpp>

#include "one_second_notifications.h"

using namespace godot;

extern "C" {
typedef void (*OSStoreCallback)(const char *, const char *);
void os_store_set_callback(OSStoreCallback);
void os_store_start(void);
void os_store_query(const char *);
void os_store_purchase(const char *, const char *);
void os_store_owned(void);
void os_store_restore(void);
void os_store_finish(const char *);
}

class OneSecondAds;
static OneSecondAds *g_ads = nullptr;
static String S(NSString *value) { return String::utf8(value ? value.UTF8String : ""); }
static NSString *N(const String &value) { return [NSString stringWithUTF8String:value.utf8().get_data()]; }

static UIViewController *root_controller() {
	for (UIScene *scene in UIApplication.sharedApplication.connectedScenes) {
		if (![scene isKindOfClass:UIWindowScene.class]) continue;
		for (UIWindow *window in ((UIWindowScene *)scene).windows) {
			if (window.isKeyWindow && window.rootViewController) return window.rootViewController;
		}
	}
	// No key window (e.g. right after a keyboard or full-screen ad): use the controller Godot draws into.
	Class service = NSClassFromString(@"GDTAppDelegateService");
	return [service respondsToSelector:@selector(viewController)] ? [service performSelector:@selector(viewController)] : nil;
}

@interface OSAdsDelegate : NSObject <GADFullScreenContentDelegate, GADBannerViewDelegate>
@property(nonatomic, copy) NSString *format;
@property(nonatomic, copy) NSString *requestId;
@end

class OneSecondAds : public Object {
	GDCLASS(OneSecondAds, Object)

public:
	GADRewardedAd *rewarded = nil;
	GADInterstitialAd *interstitial = nil;
	GADBannerView *banner = nil;
	bool banner_loading = false;
	OSAdsDelegate *full_delegate = nil;
	OSAdsDelegate *banner_delegate = nil;

	void emit(const StringName &name, const Variant &a = Variant(), const Variant &b = Variant(), const Variant &c = Variant(), const Variant &d = Variant()) {
		Array args;
		for (const Variant &v : {a, b, c, d}) {
			if (v.get_type() != Variant::NIL) args.push_back(v);
		}
		switch (args.size()) {
			case 0: emit_signal(name); break;
			case 1: emit_signal(name, args[0]); break;
			case 2: emit_signal(name, args[0], args[1]); break;
			case 3: emit_signal(name, args[0], args[1], args[2]); break;
			default: emit_signal(name, args[0], args[1], args[2], args[3]); break;
		}
	}

	bool supportsAds() { return true; }
	bool supportsStore() { return true; }
	bool billing_connected = false;

	void startBillingConnection() { os_store_start(); }
	bool isBillingConnected() { return billing_connected; }
	void queryStoreProducts(const String &csv) { os_store_query(csv.utf8().get_data()); }
	void purchaseProduct(const String &product_id, const String &request_id) {
		os_store_purchase(product_id.utf8().get_data(), request_id.utf8().get_data());
	}
	void restoreStorePurchases() { os_store_restore(); }
	void queryOwnedStorePurchases() { os_store_owned(); }
	void finishVerifiedStoreTransaction(const String &transaction_id) { os_store_finish(transaction_id.utf8().get_data()); }

	static void on_store_event(const char *signal, const char *json) {
		if (!g_ads) return;
		Array args = JSON::parse_string(String::utf8(json));
		if (String(signal) == "billing_connected") g_ads->billing_connected = true;
		args.push_front(StringName(signal));
		g_ads->callv("emit_signal", args);
	}

	void shareText(const String &text, const String &subject) {
		NSString *body = N(text);
		NSString *title = N(subject);
		dispatch_async(dispatch_get_main_queue(), ^{ present_share(body, title); });
	}

	static void present_share(NSString *body, NSString *title) {
		UIViewController *presenter = root_controller();
		while (presenter.presentedViewController && !presenter.presentedViewController.isBeingDismissed) presenter = presenter.presentedViewController;
		if (!presenter) {
			NSLog(@"[SHARE] no view controller; text copied instead");
			UIPasteboard.generalPasteboard.string = body;
			return;
		}
		UIActivityViewController *sheet = [[UIActivityViewController alloc] initWithActivityItems:@[ body ] applicationActivities:nil];
		[sheet setValue:title forKey:@"subject"];
		// iPad shows the sheet as a popover and crashes without an anchor.
		UIPopoverPresentationController *popover = sheet.popoverPresentationController;
		popover.sourceView = presenter.view;
		popover.sourceRect = CGRectMake(CGRectGetMidX(presenter.view.bounds), CGRectGetMidY(presenter.view.bounds), 0, 0);
		popover.permittedArrowDirections = 0;
		[presenter presentViewController:sheet animated:YES completion:^{ NSLog(@"[SHARE] sheet shown"); }];
	}

	void emit_consent(NSError *error) {
		UMPConsentInformation *info = UMPConsentInformation.sharedInstance;
		const char *status = "UNKNOWN";
		switch (info.consentStatus) {
			case UMPConsentStatusObtained: status = "OBTAINED"; break;
			case UMPConsentStatusNotRequired: status = "NOT_REQUIRED"; break;
			case UMPConsentStatusRequired: status = "REQUIRED"; break;
			default: break;
		}
		bool options = info.privacyOptionsRequirementStatus == UMPPrivacyOptionsRequirementStatusRequired;
		emit_signal("consent_updated", String(status), info.canRequestAds, options, S(error.localizedDescription));
	}

	void requestConsent(const String &test_device, bool force_eea) {
		UMPRequestParameters *params = [[UMPRequestParameters alloc] init];
		params.tagForUnderAgeOfConsent = YES;
		if (force_eea || !test_device.is_empty()) {
			UMPDebugSettings *debug = [[UMPDebugSettings alloc] init];
			if (force_eea) debug.geography = UMPDebugGeographyEEA;
			if (!test_device.is_empty()) debug.testDeviceIdentifiers = @[ N(test_device) ];
			params.debugSettings = debug;
		}
		[UMPConsentInformation.sharedInstance requestConsentInfoUpdateWithParameters:params completionHandler:^(NSError *error) {
			if (error) {
				g_ads->emit_consent(error);
				return;
			}
			[UMPConsentForm loadAndPresentIfRequiredFromViewController:root_controller() completionHandler:^(NSError *form_error) {
				g_ads->emit_consent(form_error);
			}];
		}];
	}

	void showPrivacyOptions() {
		[UMPConsentForm presentPrivacyOptionsFormFromViewController:root_controller() completionHandler:^(NSError *error) {
			g_ads->emit_consent(error);
		}];
	}

	void initialize(const String &test_devices) {
		GADRequestConfiguration *config = GADMobileAds.sharedInstance.requestConfiguration;
		// Same audience signals as Android: child-directed, under age of consent, G rating.
		config.ageRestrictedTreatment = GADAgeRestrictedTreatmentChild;
		config.maxAdContentRating = GADMaxAdContentRatingGeneral;
		if (!test_devices.is_empty()) config.testDeviceIdentifiers = [N(test_devices) componentsSeparatedByString:@","];
		[GADMobileAds.sharedInstance startWithCompletionHandler:^(GADInitializationStatus *) {
			g_ads->emit("initialized");
		}];
	}

	void loadRewarded(const String &unit) {
		[GADRewardedAd loadWithAdUnitID:N(unit) request:[GADRequest request] completionHandler:^(GADRewardedAd *ad, NSError *error) {
			if (error) {
				g_ads->emit("ad_failed_to_load", "rewarded", (int)error.code, S(error.localizedDescription));
				return;
			}
			g_ads->rewarded = ad;
			g_ads->emit("ad_loaded", "rewarded");
		}];
	}

	bool isRewardedReady() { return rewarded != nil; }

	void showRewardedSsv(const String &request_id, const String &user_id, const String &custom_data) {
		if (rewarded) {
			GADServerSideVerificationOptions *ssv = [[GADServerSideVerificationOptions alloc] init];
			ssv.userIdentifier = N(user_id);
			ssv.customRewardString = N(custom_data);
			rewarded.serverSideVerificationOptions = ssv;
		}
		showRewarded(request_id);
	}

	void showRewarded(const String &request_id) {
		GADRewardedAd *ad = rewarded;
		if (!ad) {
			emit("ad_failed_to_show", "rewarded", request_id, "NOT_READY");
			return;
		}
		rewarded = nil;
		ad.fullScreenContentDelegate = full(@"rewarded", request_id);
		NSString *rid = N(request_id);
		[ad presentFromRootViewController:root_controller() userDidEarnRewardHandler:^{
			GADAdReward *item = ad.adReward;
			g_ads->emit("reward_earned", S(rid), S(item.type), item.amount.intValue);
		}];
	}

	void loadInterstitial(const String &unit) {
		[GADInterstitialAd loadWithAdUnitID:N(unit) request:[GADRequest request] completionHandler:^(GADInterstitialAd *ad, NSError *error) {
			if (error) {
				g_ads->emit("ad_failed_to_load", "interstitial", (int)error.code, S(error.localizedDescription));
				return;
			}
			g_ads->interstitial = ad;
			g_ads->emit("ad_loaded", "interstitial");
		}];
	}

	bool isInterstitialReady() { return interstitial != nil; }

	void showInterstitial(const String &request_id) {
		GADInterstitialAd *ad = interstitial;
		if (!ad) {
			emit("ad_failed_to_show", "interstitial", request_id, "NOT_READY");
			return;
		}
		interstitial = nil;
		ad.fullScreenContentDelegate = full(@"interstitial", request_id);
		[ad presentFromRootViewController:root_controller()];
	}

	GADAdSize banner_size() {
		CGFloat width = UIScreen.mainScreen.bounds.size.width;
		return GADLargeAnchoredAdaptiveBannerAdSizeWithWidth(width);
	}

	int bannerHeightPx() {
		UIViewController *root = root_controller();
		CGFloat inset = root ? root.view.safeAreaInsets.bottom : 0;
		return (int)ceil((banner_size().size.height + inset) * UIScreen.mainScreen.scale);
	}

	void loadBanner(const String &unit) {
		if (banner || banner_loading) {
			if (banner) emit("ad_loaded", "banner");
			return;
		}
		UIViewController *root = root_controller();
		if (!root) return;
		banner_loading = true;
		GADBannerView *view = [[GADBannerView alloc] initWithAdSize:banner_size()];
		view.adUnitID = N(unit);
		view.rootViewController = root;
		banner_delegate = [[OSAdsDelegate alloc] init];
		banner_delegate.format = @"banner";
		view.delegate = banner_delegate;
		view.hidden = YES;
		view.translatesAutoresizingMaskIntoConstraints = NO;
		[root.view addSubview:view];
		[NSLayoutConstraint activateConstraints:@[
			[view.centerXAnchor constraintEqualToAnchor:root.view.centerXAnchor],
			[view.bottomAnchor constraintEqualToAnchor:root.view.safeAreaLayoutGuide.bottomAnchor],
		]];
		banner = view;
		[view loadRequest:[GADRequest request]];
	}

	void showBanner() {
		if (!banner || banner_loading) {
			emit("ad_failed_to_show", "banner", "", "NOT_READY");
			return;
		}
		banner.hidden = NO;
		emit("ad_showed", "banner", "");
	}

	void hideBanner() { banner.hidden = YES; }

	void destroyBanner() {
		[banner removeFromSuperview];
		banner = nil;
		banner_loading = false;
	}

	OSAdsDelegate *full(NSString *format, const String &request_id) {
		full_delegate = [[OSAdsDelegate alloc] init];
		full_delegate.format = format;
		full_delegate.requestId = N(request_id);
		return full_delegate;
	}

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("supportsAds"), &OneSecondAds::supportsAds);
		ClassDB::bind_method(D_METHOD("supportsStore"), &OneSecondAds::supportsStore);
		ClassDB::bind_method(D_METHOD("shareText", "text", "subject"), &OneSecondAds::shareText);
		ClassDB::bind_method(D_METHOD("startBillingConnection"), &OneSecondAds::startBillingConnection);
		ClassDB::bind_method(D_METHOD("isBillingConnected"), &OneSecondAds::isBillingConnected);
		ClassDB::bind_method(D_METHOD("queryStoreProducts", "csv"), &OneSecondAds::queryStoreProducts);
		ClassDB::bind_method(D_METHOD("purchaseProduct", "product_id", "request_id"), &OneSecondAds::purchaseProduct);
		ClassDB::bind_method(D_METHOD("restoreStorePurchases"), &OneSecondAds::restoreStorePurchases);
		ClassDB::bind_method(D_METHOD("queryOwnedStorePurchases"), &OneSecondAds::queryOwnedStorePurchases);
		ClassDB::bind_method(D_METHOD("finishVerifiedStoreTransaction", "transaction_id"), &OneSecondAds::finishVerifiedStoreTransaction);
		ClassDB::bind_method(D_METHOD("requestConsent", "test_device", "force_eea"), &OneSecondAds::requestConsent);
		ClassDB::bind_method(D_METHOD("showPrivacyOptions"), &OneSecondAds::showPrivacyOptions);
		ClassDB::bind_method(D_METHOD("initialize", "test_devices"), &OneSecondAds::initialize);
		ClassDB::bind_method(D_METHOD("loadRewarded", "unit"), &OneSecondAds::loadRewarded);
		ClassDB::bind_method(D_METHOD("isRewardedReady"), &OneSecondAds::isRewardedReady);
		ClassDB::bind_method(D_METHOD("showRewarded", "request_id"), &OneSecondAds::showRewarded);
		ClassDB::bind_method(D_METHOD("showRewardedSsv", "request_id", "user_id", "custom_data"), &OneSecondAds::showRewardedSsv);
		ClassDB::bind_method(D_METHOD("bannerHeightPx"), &OneSecondAds::bannerHeightPx);
		ClassDB::bind_method(D_METHOD("loadInterstitial", "unit"), &OneSecondAds::loadInterstitial);
		ClassDB::bind_method(D_METHOD("isInterstitialReady"), &OneSecondAds::isInterstitialReady);
		ClassDB::bind_method(D_METHOD("showInterstitial", "request_id"), &OneSecondAds::showInterstitial);
		ClassDB::bind_method(D_METHOD("loadBanner", "unit"), &OneSecondAds::loadBanner);
		ClassDB::bind_method(D_METHOD("showBanner"), &OneSecondAds::showBanner);
		ClassDB::bind_method(D_METHOD("hideBanner"), &OneSecondAds::hideBanner);
		ClassDB::bind_method(D_METHOD("destroyBanner"), &OneSecondAds::destroyBanner);
		const Variant::Type s = Variant::STRING;
		ADD_SIGNAL(MethodInfo("consent_updated", PropertyInfo(s, "status"), PropertyInfo(Variant::BOOL, "can_request_ads"),
				PropertyInfo(Variant::BOOL, "privacy_options_required"), PropertyInfo(s, "error")));
		ADD_SIGNAL(MethodInfo("initialized"));
		ADD_SIGNAL(MethodInfo("billing_connected"));
		ADD_SIGNAL(MethodInfo("billing_disconnected"));
		ADD_SIGNAL(MethodInfo("billing_error", PropertyInfo(s, "code"), PropertyInfo(s, "message")));
		ADD_SIGNAL(MethodInfo("products_loaded", PropertyInfo(s, "json")));
		ADD_SIGNAL(MethodInfo("product_query_failed", PropertyInfo(s, "code")));
		ADD_SIGNAL(MethodInfo("purchase_started", PropertyInfo(s, "request_id"), PropertyInfo(s, "product_id")));
		ADD_SIGNAL(MethodInfo("purchase_pending", PropertyInfo(s, "json")));
		ADD_SIGNAL(MethodInfo("purchase_cancelled", PropertyInfo(s, "request_id"), PropertyInfo(s, "product_id"), PropertyInfo(s, "code")));
		ADD_SIGNAL(MethodInfo("purchase_failed", PropertyInfo(s, "request_id"), PropertyInfo(s, "product_id"), PropertyInfo(s, "code"), PropertyInfo(s, "message")));
		ADD_SIGNAL(MethodInfo("purchase_received", PropertyInfo(s, "json")));
		ADD_SIGNAL(MethodInfo("restore_completed", PropertyInfo(s, "json")));
		ADD_SIGNAL(MethodInfo("ad_loaded", PropertyInfo(s, "format")));
		ADD_SIGNAL(MethodInfo("ad_failed_to_load", PropertyInfo(s, "format"), PropertyInfo(Variant::INT, "code"), PropertyInfo(s, "message")));
		ADD_SIGNAL(MethodInfo("ad_showed", PropertyInfo(s, "format"), PropertyInfo(s, "request_id")));
		ADD_SIGNAL(MethodInfo("ad_failed_to_show", PropertyInfo(s, "format"), PropertyInfo(s, "request_id"), PropertyInfo(s, "message")));
		ADD_SIGNAL(MethodInfo("ad_dismissed", PropertyInfo(s, "format"), PropertyInfo(s, "request_id")));
		ADD_SIGNAL(MethodInfo("reward_earned", PropertyInfo(s, "request_id"), PropertyInfo(s, "type"), PropertyInfo(Variant::INT, "amount")));
	}
};

@implementation OSAdsDelegate
- (void)adWillPresentFullScreenContent:(id<GADFullScreenPresentingAd>)ad {
	g_ads->emit("ad_showed", S(self.format), S(self.requestId));
}
- (void)ad:(id<GADFullScreenPresentingAd>)ad didFailToPresentFullScreenContentWithError:(NSError *)error {
	g_ads->emit("ad_failed_to_show", S(self.format), S(self.requestId), S(error.localizedDescription));
}
- (void)adDidDismissFullScreenContent:(id<GADFullScreenPresentingAd>)ad {
	g_ads->emit("ad_dismissed", S(self.format), S(self.requestId));
}
- (void)bannerViewDidReceiveAd:(GADBannerView *)bannerView {
	g_ads->banner_loading = false;
	g_ads->emit("ad_loaded", "banner");
}
- (void)bannerView:(GADBannerView *)bannerView didFailToReceiveAdWithError:(NSError *)error {
	g_ads->destroyBanner();
	g_ads->emit("ad_failed_to_load", "banner", (int)error.code, S(error.localizedDescription));
}
@end

static void initialize_module(ModuleInitializationLevel level) {
	if (level != MODULE_INITIALIZATION_LEVEL_SCENE) return;
	GDREGISTER_CLASS(OneSecondAds);
	g_ads = memnew(OneSecondAds);
	os_store_set_callback(&OneSecondAds::on_store_event);
	Engine::get_singleton()->register_singleton("OneSecondMonetization", g_ads);
	register_notifications();
}

static void uninitialize_module(ModuleInitializationLevel level) {
	if (level != MODULE_INITIALIZATION_LEVEL_SCENE || !g_ads) return;
	unregister_notifications();
	Engine::get_singleton()->unregister_singleton("OneSecondMonetization");
	memdelete(g_ads);
	g_ads = nullptr;
}

extern "C" GDExtensionBool GDE_EXPORT onesecond_ads_init(GDExtensionInterfaceGetProcAddress get_proc, GDExtensionClassLibraryPtr library, GDExtensionInitialization *init) {
	GDExtensionBinding::InitObject object(get_proc, library, init);
	object.register_initializer(initialize_module);
	object.register_terminator(uninitialize_module);
	object.set_minimum_library_initialization_level(MODULE_INITIALIZATION_LEVEL_SCENE);
	return object.init();
}
