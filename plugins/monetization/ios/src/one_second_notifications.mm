// iOS counterpart of OneSecondNotificationsPlugin.kt: same singleton name, methods and signals (APNs + FCM).
// Firebase is linked statically into the app by addons/mobile_firebase, so it is only reached through the ObjC runtime here.
#import <UIKit/UIKit.h>
#import <UserNotifications/UserNotifications.h>
#import <objc/runtime.h>

#include <godot_cpp/classes/engine.hpp>
#include <godot_cpp/core/class_db.hpp>

#include "one_second_notifications.h"

using namespace godot;

@protocol OSMessaging <NSObject>
@property(nonatomic, weak) id delegate;
@property(nonatomic, copy) NSData *APNSToken;
@property(nonatomic, getter=isAutoInitEnabled) BOOL autoInitEnabled;
- (void)tokenWithCompletion:(void (^)(NSString *token, NSError *error))completion;
- (void)deleteTokenWithCompletion:(void (^)(NSError *error))completion;
@end
@interface NSObject (OSFirebase)
+ (id)defaultApp;
+ (id<OSMessaging>)messaging;
@end

static NSArray<NSString *> *const kPayloadKeys = @[ @"version", @"notification_id", @"type", @"destination", @"entity_id", @"category" ];
static NSString *const kLocalPrefix = @"local_";

/// nil until FIRApp is configured; +messaging raises without a default app.
static id<OSMessaging> messaging() {
	Class app = NSClassFromString(@"FIRApp"), cls = NSClassFromString(@"FIRMessaging");
	return app && cls && [app defaultApp] ? [cls messaging] : nil;
}

static NSString *payload_json(NSDictionary *info, NSDictionary *extra) {
	NSMutableDictionary *out = [NSMutableDictionary dictionaryWithDictionary:extra];
	for (NSString *key in kPayloadKeys) {
		if ([info[key] isKindOfClass:NSString.class]) out[key] = info[key];
	}
	if (!out.count) return @"";
	return [[NSString alloc] initWithData:[NSJSONSerialization dataWithJSONObject:out options:0 error:nil] encoding:NSUTF8StringEncoding];
}

class OneSecondNotifications;
static OneSecondNotifications *g_push = nullptr;
static bool g_initialized = false;
static bool g_wants_token = false;
static NSString *g_opened = @"";

static void emit_push(const char *signal, NSString *value) {
	String text = String::utf8(value.UTF8String ?: "");
	dispatch_async(dispatch_get_main_queue(), ^{
		if (g_push && g_initialized) ((Object *)g_push)->emit_signal(signal, text);
	});
}

@interface OSPushDelegate : NSObject <UNUserNotificationCenterDelegate>
@end
static OSPushDelegate *g_delegate = nil;

static void request_token() {
	id<OSMessaging> fcm = messaging();
	if (!fcm) {
		emit_push("token_failed", @"FIREBASE_UNAVAILABLE");
		return;
	}
	[fcm tokenWithCompletion:^(NSString *token, NSError *error) {
		dispatch_async(dispatch_get_main_queue(), ^{
			if (!g_wants_token) return;
			// State only; the token itself is never logged.
			NSLog(@"[Push] FCM token %@", token.length ? @"ready" : [NSString stringWithFormat:@"failed: %@ %ld", error.domain, (long)error.code]);
			if (token.length) emit_push("token_received", token);
			else emit_push("token_failed", error ? [NSString stringWithFormat:@"FCM_%ld", (long)error.code] : @"EMPTY_TOKEN");
		});
	}];
}

@implementation OSPushDelegate
- (void)userNotificationCenter:(UNUserNotificationCenter *)center willPresentNotification:(UNNotification *)notification
		withCompletionHandler:(void (^)(UNNotificationPresentationOptions))done {
	UNNotificationContent *content = notification.request.content;
	if (!g_initialized || [notification.request.identifier hasPrefix:kLocalPrefix]) {
		done(UNNotificationPresentationOptionBanner | UNNotificationPresentationOptionList);
		return;
	}
	// The game shows its own banner while it is in the foreground.
	emit_push("message_received", payload_json(content.userInfo, @{@"title" : content.title ?: @"", @"body" : content.body ?: @""}));
	done(UNNotificationPresentationOptionNone);
}

- (void)userNotificationCenter:(UNUserNotificationCenter *)center didReceiveNotificationResponse:(UNNotificationResponse *)response
		withCompletionHandler:(void (^)(void))done {
	if ([response.actionIdentifier isEqualToString:UNNotificationDefaultActionIdentifier]) {
		NSString *json = payload_json(response.notification.request.content.userInfo, @{});
		dispatch_async(dispatch_get_main_queue(), ^{
			if (!json.length) return;
			if (g_initialized) emit_push("notification_opened", json);
			else g_opened = json;
		});
	}
	done();
}

// FIRMessagingDelegate: also fires when FCM rotates the token.
- (void)messaging:(id)fcm didReceiveRegistrationToken:(NSString *)token {
	dispatch_async(dispatch_get_main_queue(), ^{
		if (g_wants_token && token.length) emit_push("token_received", token);
	});
}
@end

static void did_register(id, SEL, UIApplication *, NSData *token) {
	id<OSMessaging> fcm = messaging();
	fcm.APNSToken = token;
	NSLog(@"[Push] APNs registered");
	if (g_wants_token) request_token();
}

static void did_fail(id, SEL, UIApplication *, NSError *error) {
	NSLog(@"[Push] APNs failed: %@", error.localizedDescription);
	emit_push("token_failed", [NSString stringWithFormat:@"APNS_%ld", (long)error.code]);
}

static BOOL (*g_did_finish)(id, SEL, UIApplication *, NSDictionary *) = nullptr;
static BOOL did_finish(id self, SEL cmd, UIApplication *app, NSDictionary *options) {
	// iOS only delivers the tap that launched the app to a delegate set before launch finishes.
	g_delegate = [[OSPushDelegate alloc] init];
	UNUserNotificationCenter.currentNotificationCenter.delegate = g_delegate;
	return g_did_finish(self, cmd, app, options);
}

/// Godot's app delegate has no remote notification callbacks. This framework loads before main(), so they are added in time.
__attribute__((constructor)) static void hook_app_delegate() {
	Class cls = objc_getClass("GDTApplicationDelegate");
	Method finish = class_getInstanceMethod(cls, @selector(application:didFinishLaunchingWithOptions:));
	if (!finish) {
		NSLog(@"[Push] Godot app delegate not found; remote notifications are off.");
		return;
	}
	g_did_finish = (BOOL (*)(id, SEL, UIApplication *, NSDictionary *))method_setImplementation(finish, (IMP)did_finish);
	class_addMethod(cls, @selector(application:didRegisterForRemoteNotificationsWithDeviceToken:), (IMP)did_register, "v@:@@");
	class_addMethod(cls, @selector(application:didFailToRegisterForRemoteNotificationsWithError:), (IMP)did_fail, "v@:@@");
}

class OneSecondNotifications : public Object {
	GDCLASS(OneSecondNotifications, Object)

	static UNUserNotificationCenter *center() { return UNUserNotificationCenter.currentNotificationCenter; }
	static NSString *text(const String &value) { return [NSString stringWithUTF8String:value.utf8().get_data()]; }
	static NSString *local_id(int id) { return [NSString stringWithFormat:@"%@%d", kLocalPrefix, id]; }

public:
	void initialize() { g_initialized = true; }

	String permissionStatus() {
		static UNAuthorizationStatus status = UNAuthorizationStatusNotDetermined;
		dispatch_semaphore_t ready = dispatch_semaphore_create(0);
		[center() getNotificationSettingsWithCompletionHandler:^(UNNotificationSettings *settings) {
			status = settings.authorizationStatus;
			dispatch_semaphore_signal(ready);
		}];
		// Answered on a background queue; on a timeout the last known value is used.
		dispatch_semaphore_wait(ready, dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC));
		if (status == UNAuthorizationStatusNotDetermined) return "not_determined";
		return status == UNAuthorizationStatusDenied ? "denied" : "granted";
	}

	void requestPermission() {
		[center() requestAuthorizationWithOptions:UNAuthorizationOptionAlert | UNAuthorizationOptionBadge | UNAuthorizationOptionSound
								completionHandler:^(BOOL granted, NSError *error) {
									emit_push("permission_result", granted ? @"granted" : @"denied");
								}];
	}

	void openSettings() {
		NSString *url = UIApplicationOpenSettingsURLString;
		if (@available(iOS 16.0, *)) url = UIApplicationOpenNotificationSettingsURLString;
		[UIApplication.sharedApplication openURL:[NSURL URLWithString:url] options:@{} completionHandler:nil];
	}

	void fetchToken() {
		id<OSMessaging> fcm = messaging();
		if (!fcm) {
			emit_push("token_failed", @"FIREBASE_UNAVAILABLE");
			return;
		}
		g_wants_token = true;
		fcm.delegate = g_delegate;
		fcm.autoInitEnabled = YES;
		// FCM needs the APNs token first; did_register continues from here.
		[UIApplication.sharedApplication registerForRemoteNotifications];
	}

	void deleteToken() {
		g_wants_token = false;
		id<OSMessaging> fcm = messaging();
		fcm.autoInitEnabled = NO;
		[fcm deleteTokenWithCompletion:^(NSError *error) {}];
	}

	String consumeLaunchPayload() {
		String json = String::utf8(g_opened.UTF8String);
		g_opened = @"";
		return json;
	}

	bool scheduleLocal(int id, const String &category, const String &title, const String &body, int delay_seconds, const String &payload_text) {
		UNMutableNotificationContent *content = [[UNMutableNotificationContent alloc] init];
		content.title = text(title);
		content.body = text(body);
		content.threadIdentifier = text(category);
		::id payload = [NSJSONSerialization JSONObjectWithData:[text(payload_text) dataUsingEncoding:NSUTF8StringEncoding] options:0 error:nil];
		if ([payload isKindOfClass:NSDictionary.class]) content.userInfo = payload;
		UNTimeIntervalNotificationTrigger *trigger = [UNTimeIntervalNotificationTrigger triggerWithTimeInterval:MAX(delay_seconds, 60) repeats:NO];
		[center() addNotificationRequest:[UNNotificationRequest requestWithIdentifier:local_id(id) content:content trigger:trigger] withCompletionHandler:nil];
		return true;
	}

	void cancelLocal(int id) { [center() removePendingNotificationRequestsWithIdentifiers:@[ local_id(id) ]]; }
	void cancelAllLocal() { [center() removeAllPendingNotificationRequests]; }

	void clearDelivered() {
		[center() removeAllDeliveredNotifications];
		UIApplication.sharedApplication.applicationIconBadgeNumber = 0;
	}

	String timezoneId() { return String::utf8(NSTimeZone.localTimeZone.name.UTF8String); }

protected:
	static void _bind_methods() {
		ClassDB::bind_method(D_METHOD("initialize"), &OneSecondNotifications::initialize);
		ClassDB::bind_method(D_METHOD("permissionStatus"), &OneSecondNotifications::permissionStatus);
		ClassDB::bind_method(D_METHOD("requestPermission"), &OneSecondNotifications::requestPermission);
		ClassDB::bind_method(D_METHOD("openSettings"), &OneSecondNotifications::openSettings);
		ClassDB::bind_method(D_METHOD("fetchToken"), &OneSecondNotifications::fetchToken);
		ClassDB::bind_method(D_METHOD("deleteToken"), &OneSecondNotifications::deleteToken);
		ClassDB::bind_method(D_METHOD("consumeLaunchPayload"), &OneSecondNotifications::consumeLaunchPayload);
		ClassDB::bind_method(D_METHOD("scheduleLocal", "id", "category", "title", "body", "delay_seconds", "payload_json"), &OneSecondNotifications::scheduleLocal);
		ClassDB::bind_method(D_METHOD("cancelLocal", "id"), &OneSecondNotifications::cancelLocal);
		ClassDB::bind_method(D_METHOD("cancelAllLocal"), &OneSecondNotifications::cancelAllLocal);
		ClassDB::bind_method(D_METHOD("clearDelivered"), &OneSecondNotifications::clearDelivered);
		ClassDB::bind_method(D_METHOD("timezoneId"), &OneSecondNotifications::timezoneId);
		for (const char *signal : {"token_received", "token_failed", "permission_result", "message_received", "notification_opened"}) {
			ADD_SIGNAL(MethodInfo(signal, PropertyInfo(Variant::STRING, "value")));
		}
	}
};

void register_notifications() {
	GDREGISTER_CLASS(OneSecondNotifications);
	g_push = memnew(OneSecondNotifications);
	Engine::get_singleton()->register_singleton("OneSecondNotifications", g_push);
}

void unregister_notifications() {
	if (!g_push) return;
	Engine::get_singleton()->unregister_singleton("OneSecondNotifications");
	memdelete(g_push);
	g_push = nullptr;
}
