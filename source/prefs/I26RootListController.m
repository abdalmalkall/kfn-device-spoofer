#import <Preferences/PSListController.h>
#import <Preferences/PSSpecifier.h>
#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <spawn.h>

extern char **environ;
static CFStringRef const kDomain = CFSTR("com.roboa.ios26spoofer");
static CFStringRef const kNotification = CFSTR("com.roboa.ios26spoofer/preferences.changed");

static NSString *KFNGet(CFStringRef key, NSString *fallback) {
    CFPreferencesAppSynchronize(kDomain);
    CFTypeRef value = CFPreferencesCopyAppValue(key, kDomain);
    if (!value) return fallback;
    NSString *result = fallback;
    if (CFGetTypeID(value) == CFStringGetTypeID() &&
        [(__bridge NSString *)value length]) {
        result = [(__bridge NSString *)value copy];
    }
    CFRelease(value);
    return result;
}

static void KFNSave(CFStringRef key, NSString *value) {
    CFPreferencesSetAppValue(key, (__bridge CFStringRef)value, kDomain);
    CFPreferencesAppSynchronize(kDomain);
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(), kNotification,
        NULL, NULL, YES);
}

@interface I26RootListController : PSListController
@end

@implementation I26RootListController
- (NSArray *)specifiers {
    if (!_specifiers) {
        _specifiers = [self loadSpecifiersFromPlistName:@"Root" target:self];
    }
    return _specifiers;
}

- (void)setPreferenceValue:(id)value specifier:(PSSpecifier *)specifier {
    [super setPreferenceValue:value specifier:specifier];
    CFPreferencesAppSynchronize(kDomain);
    CFNotificationCenterPostNotification(
        CFNotificationCenterGetDarwinNotifyCenter(), kNotification,
        NULL, NULL, YES);
}

- (void)editValueForKey:(CFStringRef)key
                  title:(NSString *)title
            defaultText:(NSString *)defaultText {
    NSString *current = KFNGet(key, defaultText);
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:title
                        message:@"Display only in Settings > General > About."
                 preferredStyle:UIAlertControllerStyleAlert];
    [alert addTextFieldWithConfigurationHandler:^(UITextField *field) {
        field.text = current;
        field.clearButtonMode = UITextFieldViewModeWhileEditing;
        field.autocorrectionType = UITextAutocorrectionTypeNo;
        field.autocapitalizationType = UITextAutocapitalizationTypeNone;
    }];
    [alert addAction:[UIAlertAction actionWithTitle:@"Cancel"
        style:UIAlertActionStyleCancel handler:nil]];
    [alert addAction:[UIAlertAction actionWithTitle:@"Save"
        style:UIAlertActionStyleDefault handler:^(__unused UIAlertAction *action) {
            UITextField *field = alert.textFields.firstObject;
            NSString *value = [field.text stringByTrimmingCharactersInSet:
                [NSCharacterSet whitespaceAndNewlineCharacterSet]];
            if (value.length > 0 && value.length <= 100) {
                KFNSave(key, value);
            } else {
                UIAlertController *error = [UIAlertController
                    alertControllerWithTitle:@"Invalid value"
                                    message:@"Use 1 to 100 characters."
                             preferredStyle:UIAlertControllerStyleAlert];
                [error addAction:[UIAlertAction actionWithTitle:@"OK"
                    style:UIAlertActionStyleDefault handler:nil]];
                [self presentViewController:error animated:YES completion:nil];
            }
        }]];
    [self presentViewController:alert animated:YES completion:nil];
}

- (void)editVersion {
    [self editValueForKey:CFSTR("displayVersion")
                  title:@"Displayed iOS Version"
            defaultText:@"26.0"];
}
- (void)editModel {
    [self editValueForKey:CFSTR("displayModel")
                  title:@"Displayed Device Model"
            defaultText:@"iPhone 18 Pro Max"];
}
- (void)resetValues {
    KFNSave(CFSTR("displayVersion"), @"26.0");
    KFNSave(CFSTR("displayModel"), @"iPhone 18 Pro Max");
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"Defaults restored"
                        message:@"iOS 26.0 / iPhone 18 Pro Max"
                 preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK"
        style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}
- (void)respringNow {
    const char *paths[] = {
        "/var/jb/usr/bin/sbreload",
        "/usr/bin/sbreload",
        "/var/jb/usr/bin/killall"
    };
    for (unsigned i = 0; i < 3; i++) {
        char *const argsS[] = {(char *)paths[i], NULL};
        char *const argsK[] = {(char *)paths[i], (char *)"-9",
                              (char *)"SpringBoard", NULL};
        pid_t pid = 0;
        int status = posix_spawn(&pid, paths[i], NULL, NULL,
                                 i == 2 ? argsK : argsS, environ);
        if (status == 0) return;
    }
    UIAlertController *alert = [UIAlertController
        alertControllerWithTitle:@"Apply changes"
                        message:@"Close and reopen Settings to see updates."
                 preferredStyle:UIAlertControllerStyleAlert];
    [alert addAction:[UIAlertAction actionWithTitle:@"OK"
        style:UIAlertActionStyleDefault handler:nil]];
    [self presentViewController:alert animated:YES completion:nil];
}

// Editable blue Lock Screen items (stored in the same CFPreferences domain).
- (void)editLockTask1 {
    [self editValueForKey:CFSTR("lockTask1") title:@"First task"
              defaultText:@"Prepare for review"];
}
- (void)editLockTask2 {
    [self editValueForKey:CFSTR("lockTask2") title:@"Second task"
              defaultText:@"Finish my design"];
}
- (void)editLockTask3 {
    [self editValueForKey:CFSTR("lockTask3") title:@"Third task"
              defaultText:@"Prepare concept"];
}
- (void)editLockBatteryLabel {
    [self editValueForKey:CFSTR("lockBatteryLabel") title:@"Battery caption"
              defaultText:@"iPhone battery"];
}
@end
