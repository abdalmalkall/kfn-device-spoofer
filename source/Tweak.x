#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <CoreFoundation/CoreFoundation.h>

// KFN Device Spoofer v1.3.0: presentation-only, Preferences.app only.
// Does NOT hook UIDevice version/model or MobileGestalt system APIs.
static CFStringRef const kDomain = CFSTR("com.roboa.ios26spoofer");
static CFStringRef const kNotification = CFSTR("com.roboa.ios26spoofer/preferences.changed");
static BOOL kEnabled = YES;
static NSString *kRealVersion;
static NSString *kFakeVersion;
static NSString *kFakeModel;

static NSString *KFNReadString(CFStringRef key, NSString *fallback) {
    CFTypeRef value = CFPreferencesCopyAppValue(key, kDomain);
    if (!value) return fallback;
    NSString *result = fallback;
    if (CFGetTypeID(value) == CFStringGetTypeID()) {
        NSString *v = (__bridge NSString *)value;
        if (v.length > 0 && v.length <= 100) result = [v copy];
    }
    CFRelease(value);
    return result;
}

static void KFNReload(void) {
    CFPreferencesAppSynchronize(kDomain);
    CFTypeRef flag = CFPreferencesCopyAppValue(CFSTR("enabled"), kDomain);
    kEnabled = !flag || (CFGetTypeID(flag) == CFBooleanGetTypeID() &&
                         CFBooleanGetValue((CFBooleanRef)flag));
    if (flag) CFRelease(flag);
    kFakeVersion = KFNReadString(CFSTR("displayVersion"), @"26.0");
    kFakeModel = KFNReadString(CFSTR("displayModel"), @"iPhone 18 Pro Max");
}

static void KFNDidChange(CFNotificationCenterRef center, void *observer,
                         CFStringRef name, const void *object,
                         CFDictionaryRef userInfo) {
    KFNReload();
}

static NSString *KFNChangedLabel(NSString *value) {
    if (!kEnabled || !value.length) return value;
    NSString *result = value;
    if (kRealVersion.length && kFakeVersion.length) {
        result = [result stringByReplacingOccurrencesOfString:kRealVersion
                                                   withString:kFakeVersion];
    }
    if (kFakeModel.length) {
        result = [result stringByReplacingOccurrencesOfString:@"iPhone X"
                                                   withString:kFakeModel];
    }
    return result;
}

static NSAttributedString *KFNChangedAttributed(NSAttributedString *value) {
    if (!kEnabled || !value.length) return value;
    NSString *original = value.string;
    if ([KFNChangedLabel(original) isEqualToString:original]) return value;
    NSMutableAttributedString *result = [value mutableCopy];
    NSArray<NSArray<NSString *> *> *pairs = @[
        @[kRealVersion ?: @"", kFakeVersion ?: @""],
        @[@"iPhone X", kFakeModel ?: @""]
    ];
    for (NSArray<NSString *> *pair in pairs) {
        NSString *before = pair[0];
        NSString *after = pair[1];
        if (!before.length || !after.length) continue;
        NSRange range = [result.string rangeOfString:before];
        while (range.location != NSNotFound) {
            [result replaceCharactersInRange:range withString:after];
            range = [result.string rangeOfString:before];
        }
    }
    return result;
}

%hook UILabel
- (void)setText:(NSString *)text {
    %orig(KFNChangedLabel(text));
}
- (void)setAttributedText:(NSAttributedString *)text {
    %orig(KFNChangedAttributed(text));
}
%end

// Covers labels populated by custom Settings cells, including reused cells.
static void KFNUpdateLabels(UIView *view, NSUInteger depth) {
    if (!kEnabled || depth > 8 || !view) return;
    if ([view isKindOfClass:[UILabel class]]) {
        UILabel *label = (UILabel *)view;
        NSString *oldText = label.text;
        NSString *newText = KFNChangedLabel(oldText);
        if (newText && ![newText isEqualToString:oldText]) {
            label.text = newText;
        }
    }
    for (UIView *child in view.subviews) KFNUpdateLabels(child, depth + 1);
}

%hook UITableViewCell
- (void)layoutSubviews {
    %orig;
    KFNUpdateLabels(self, 0);
}
%end

%ctor {
    @autoreleasepool {
        NSString *bundleID = [[NSBundle mainBundle] bundleIdentifier];
        if (![bundleID isEqualToString:@"com.apple.Preferences"]) return;
        kRealVersion = [[[UIDevice currentDevice] systemVersion] copy];
        KFNReload();
        CFNotificationCenterAddObserver(
            CFNotificationCenterGetDarwinNotifyCenter(), NULL,
            KFNDidChange, kNotification, NULL,
            CFNotificationSuspensionBehaviorDeliverImmediately);
        %init;
    }
}
