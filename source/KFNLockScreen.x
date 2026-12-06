#import <UIKit/UIKit.h>
#import <Foundation/Foundation.h>
#import <QuartzCore/QuartzCore.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#import <objc/message.h>

// KFN Blue Lock Screen for iOS 16 rootless. A visual, noninteractive overlay.
// Original iOS lock and passcode mechanisms are never replaced.
static CFStringRef const KFNLockDomain = CFSTR("com.roboa.ios26spoofer");
static CFStringRef const KFNLockChanged = CFSTR("com.roboa.ios26spoofer/preferences.changed");
static const void *KFNLockKey = &KFNLockKey;
static __weak UIViewController *KFNActiveCoverSheet;

static BOOL KFNLockBool(CFStringRef key, BOOL fallback) {
    CFPreferencesAppSynchronize(KFNLockDomain);
    CFTypeRef v = CFPreferencesCopyAppValue(key, KFNLockDomain);
    if (!v) return fallback;
    BOOL out = fallback;
    if (CFGetTypeID(v) == CFBooleanGetTypeID()) out = CFBooleanGetValue((CFBooleanRef)v);
    CFRelease(v);
    return out;
}

static NSString *KFNLockString(CFStringRef key, NSString *fallback) {
    CFPreferencesAppSynchronize(KFNLockDomain);
    CFTypeRef v = CFPreferencesCopyAppValue(key, KFNLockDomain);
    if (!v) return fallback;
    NSString *out = fallback;
    if (CFGetTypeID(v) == CFStringGetTypeID()) {
        NSString *candidate = (__bridge NSString *)v;
        if (candidate.length > 0 && candidate.length <= 100) out = [candidate copy];
    }
    CFRelease(v);
    return out;
}

static UIColor *KFNBlue(CGFloat r, CGFloat g, CGFloat b, CGFloat a) {
    return [UIColor colorWithRed:r green:g blue:b alpha:a];
}

static BOOL KFNIsActuallyLocked(void) {
    Class cls = NSClassFromString(@"SBLockScreenManager");
    SEL shared = NSSelectorFromString(@"sharedInstance");
    SEL locked = NSSelectorFromString(@"isUILocked");
    if (!cls || ![cls respondsToSelector:shared]) return NO;
    id manager = ((id (*)(id, SEL))objc_msgSend)((id)cls, shared);
    if (!manager || ![manager respondsToSelector:locked]) return NO;
    return ((BOOL (*)(id, SEL))objc_msgSend)(manager, locked);
}

@interface KFNBlueLockOverlay : UIView
@property (nonatomic, strong) CAGradientLayer *backGradient;
@property (nonatomic, strong) CAGradientLayer *upperGlow;
@property (nonatomic, strong) CAGradientLayer *lowerGlow;
@property (nonatomic, strong) UILabel *dateText;
@property (nonatomic, strong) UILabel *clockText;
@property (nonatomic, strong) UILabel *batteryText;
@property (nonatomic, strong) UILabel *accessoryText;
@property (nonatomic, strong) UIView *batteryTrack;
@property (nonatomic, strong) UIView *batteryFill;
@property (nonatomic, strong) NSArray<UILabel *> *taskTexts;
@property (nonatomic, strong) NSTimer *refreshTimer;
- (void)reloadAppearance;
@end

@implementation KFNBlueLockOverlay

- (UILabel *)labelWithSize:(CGFloat)size color:(UIColor *)color {
    UILabel *label = [[UILabel alloc] initWithFrame:CGRectZero];
    label.font = [UIFont fontWithName:@"HelveticaNeue-Light" size:size] ?: [UIFont systemFontOfSize:size];
    label.textColor = color;
    label.backgroundColor = [UIColor clearColor];
    label.adjustsFontSizeToFitWidth = YES;
    label.minimumScaleFactor = 0.68;
    [self addSubview:label];
    return label;
}

- (instancetype)initWithFrame:(CGRect)frame {
    if ((self = [super initWithFrame:frame])) {
        // All touches pass through to iOS (unlock, flashlight, camera and passcode).
        self.userInteractionEnabled = NO;
        self.backgroundColor = [UIColor clearColor];
        self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;

        self.backGradient = [CAGradientLayer layer];
        self.backGradient.colors = @[(id)KFNBlue(0.015,0.025,0.075,1).CGColor,
                                     (id)KFNBlue(0.015,0.07,0.27,1).CGColor,
                                     (id)KFNBlue(0.01,0.027,0.085,1).CGColor];
        self.backGradient.locations = @[@0,@0.48,@1];
        self.backGradient.startPoint = CGPointMake(0.0,0.0);
        self.backGradient.endPoint = CGPointMake(0.9,1.0);
        [self.layer addSublayer:self.backGradient];

        self.upperGlow = [CAGradientLayer layer];
        self.upperGlow.type = kCAGradientLayerRadial;
        self.upperGlow.colors = @[(id)KFNBlue(0.03,0.33,1.0,0.73).CGColor,
                                  (id)KFNBlue(0.00,0.12,0.7,0.22).CGColor,
                                  (id)KFNBlue(0,0,0,0).CGColor];
        self.upperGlow.startPoint = CGPointMake(0.82,0.14);
        self.upperGlow.endPoint = CGPointMake(1.5,0.88);
        [self.layer addSublayer:self.upperGlow];

        self.lowerGlow = [CAGradientLayer layer];
        self.lowerGlow.type = kCAGradientLayerRadial;
        self.lowerGlow.colors = @[(id)KFNBlue(0.0,0.54,1.0,0.68).CGColor,
                                  (id)KFNBlue(0.02,0.24,0.76,0.22).CGColor,
                                  (id)KFNBlue(0,0,0,0).CGColor];
        self.lowerGlow.startPoint = CGPointMake(0.06,0.93);
        self.lowerGlow.endPoint = CGPointMake(0.86,0.18);
        [self.layer addSublayer:self.lowerGlow];

        UIColor *light = KFNBlue(0.40,0.88,1,1);
        self.dateText = [self labelWithSize:16 color:light];
        self.dateText.textAlignment = NSTextAlignmentCenter;
        self.clockText = [self labelWithSize:188 color:light];
        self.clockText.font = [UIFont fontWithName:@"HelveticaNeue-UltraLight" size:188] ?: [UIFont systemFontOfSize:188 weight:UIFontWeightUltraLight];
        self.clockText.minimumScaleFactor = 0.53;
        self.clockText.textAlignment = NSTextAlignmentCenter;
        self.clockText.layer.shadowColor = KFNBlue(0.1,0.65,1.0,1).CGColor;
        self.clockText.layer.shadowOpacity = 0.5;
        self.clockText.layer.shadowRadius = 21;
        self.clockText.layer.shadowOffset = CGSizeZero;

        self.batteryText = [self labelWithSize:14 color:light];
        self.accessoryText = [self labelWithSize:12 color:KFNBlue(0.43,0.75,0.9,0.86)];
        self.batteryTrack = [[UIView alloc] initWithFrame:CGRectZero];
        self.batteryTrack.backgroundColor = KFNBlue(0.14,0.42,0.61,0.7);
        self.batteryTrack.layer.cornerRadius = 3;
        [self addSubview:self.batteryTrack];
        self.batteryFill = [[UIView alloc] initWithFrame:CGRectZero];
        self.batteryFill.backgroundColor = light;
        self.batteryFill.layer.cornerRadius = 3;
        [self.batteryTrack addSubview:self.batteryFill];

        NSMutableArray *taskLabels = [NSMutableArray array];
        for (int i = 0; i < 3; ++i) {
            UILabel *label = [self labelWithSize:11 color:KFNBlue(0.49,0.79,0.98,0.94)];
            label.lineBreakMode = NSLineBreakByTruncatingTail;
            [taskLabels addObject:label];
        }
        self.taskTexts = taskLabels;
        [UIDevice currentDevice].batteryMonitoringEnabled = YES;
        [self reloadAppearance];
        self.refreshTimer = [NSTimer scheduledTimerWithTimeInterval:15
                                                             target:self
                                                           selector:@selector(updateLiveContent)
                                                           userInfo:nil repeats:YES];
    }
    return self;
}

- (void)willMoveToSuperview:(UIView *)newSuperview {
    if (!newSuperview) {
        [self.refreshTimer invalidate];
        self.refreshTimer = nil;
    }
    [super willMoveToSuperview:newSuperview];
}

- (void)reloadAppearance {
    BOOL showBattery = KFNLockBool(CFSTR("lockBattery"), YES);
    BOOL showTasks = KFNLockBool(CFSTR("lockTasks"), YES);
    self.batteryText.hidden = !showBattery;
    self.accessoryText.hidden = !showBattery;
    self.batteryTrack.hidden = !showBattery;
    for (UILabel *label in self.taskTexts) label.hidden = !showTasks;

    NSArray *names = @[
        KFNLockString(CFSTR("lockTask1"), @"Prepare for review"),
        KFNLockString(CFSTR("lockTask2"), @"Finish my design"),
        KFNLockString(CFSTR("lockTask3"), @"Prepare concept")
    ];
    [self.taskTexts enumerateObjectsUsingBlock:^(UILabel *label, NSUInteger idx, BOOL *stop) {
        label.text = [@"○ " stringByAppendingString:names[idx]];
    }];
    [self updateLiveContent];
}

- (void)updateLiveContent {
    NSDate *now = [NSDate date];
    NSDateFormatter *df = [[NSDateFormatter alloc] init];
    df.locale = [NSLocale localeWithLocaleIdentifier:@"en_US_POSIX"];
    df.dateFormat = @"EEE d MMM";
    self.dateText.text = [df stringFromDate:now];
    df.dateFormat = KFNLockBool(CFSTR("lock24Hour"), YES) ? @"HH:mm" : @"hh:mm";
    self.clockText.text = [df stringFromDate:now];
    float charge = [UIDevice currentDevice].batteryLevel;
    self.batteryText.text = (charge >= 0.0f) ?
        [NSString stringWithFormat:@"◉  %.0f%%",charge*100.0f] : @"◉  --%";
    self.accessoryText.text = KFNLockString(CFSTR("lockBatteryLabel"), @"iPhone battery");
    [self setNeedsLayout];
}

- (void)layoutSubviews {
    [super layoutSubviews];
    CGFloat w = CGRectGetWidth(self.bounds), h = CGRectGetHeight(self.bounds);
    if (w < 100 || h < 200) return;

    // Stop the opaque background above the *native* iOS flashlight/camera buttons.
    CGFloat opaqueHeight = MAX(0,h - 120);
    CGRect back = CGRectMake(0,0,w,opaqueHeight);
    self.backGradient.frame = back;
    self.upperGlow.frame = back;
    self.lowerGlow.frame = back;

    CGFloat top = MAX(self.safeAreaInsets.top,44);
    self.dateText.frame = CGRectMake(16, top+28, w-32, 25);
    self.clockText.frame = CGRectMake(4,top+87,w-8,230);

    CGFloat y = h-235;
    CGFloat sectionWidth = (w-54)*0.44;
    self.batteryText.frame = CGRectMake(20,y+4,sectionWidth,22);
    self.accessoryText.frame = CGRectMake(20,y+25,sectionWidth,20);
    self.batteryTrack.frame = CGRectMake(20,y+52,sectionWidth,6);
    float level = [UIDevice currentDevice].batteryLevel;
    CGFloat percentage = (level >= 0.0f) ? MAX(0,MIN(1,level)) : 0;
    self.batteryFill.frame = CGRectMake(0,0,sectionWidth*percentage,6);

    CGFloat rightX = 20 + sectionWidth + 16;
    CGFloat rightWidth = MAX(60,w-rightX-14);
    for (NSUInteger i=0;i<self.taskTexts.count;i++) {
        self.taskTexts[i].frame = CGRectMake(rightX,y+(i*18),rightWidth,18);
    }
}
@end

static void KFNRefreshLockScreen(UIViewController *vc) {
    if (!vc || !vc.isViewLoaded) return;
    UIView *host = vc.view;
    KFNBlueLockOverlay *overlay = objc_getAssociatedObject(host,KFNLockKey);
    BOOL enabled = KFNLockBool(CFSTR("lockThemeEnabled"), NO);
    BOOL visible = enabled && KFNIsActuallyLocked() && host.window != nil;

    if (!visible) {
        if (overlay) {
            [overlay removeFromSuperview];
            objc_setAssociatedObject(host,KFNLockKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        }
        return;
    }
    if (!overlay) {
        overlay = [[KFNBlueLockOverlay alloc] initWithFrame:host.bounds];
        objc_setAssociatedObject(host,KFNLockKey,overlay,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
        [host addSubview:overlay];
    }
    overlay.frame = host.bounds;
    [overlay reloadAppearance];
    // Put the visual overlay above stock widgets without stealing touch events.
    [host bringSubviewToFront:overlay];
}

static void KFNLockPrefsChanged(CFNotificationCenterRef center, void *observer,
                                CFStringRef name, const void *object,
                                CFDictionaryRef userInfo) {
    dispatch_async(dispatch_get_main_queue(), ^{
        if (KFNActiveCoverSheet) KFNRefreshLockScreen(KFNActiveCoverSheet);
    });
}

%group KFNBlueLockGroup
%hook CSCoverSheetViewController
- (void)viewDidAppear:(BOOL)animated {
    %orig;
    KFNActiveCoverSheet = (UIViewController *)self;
    KFNRefreshLockScreen((UIViewController *)self);
}
- (void)viewDidLayoutSubviews {
    %orig;
    if (KFNActiveCoverSheet == (UIViewController *)self) {
        KFNRefreshLockScreen((UIViewController *)self);
    }
}
- (void)viewWillDisappear:(BOOL)animated {
    UIView *host = ((UIViewController *)self).view;
    KFNBlueLockOverlay *overlay = objc_getAssociatedObject(host,KFNLockKey);
    [overlay removeFromSuperview];
    objc_setAssociatedObject(host,KFNLockKey,nil,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    if (KFNActiveCoverSheet == (UIViewController *)self) KFNActiveCoverSheet = nil;
    %orig;
}
%end
%end

%ctor {
    @autoreleasepool {
        if (![[[NSBundle mainBundle] bundleIdentifier] isEqualToString:@"com.apple.springboard"]) return;
        if (!NSClassFromString(@"CSCoverSheetViewController")) return;
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(),
                                        NULL,KFNLockPrefsChanged,KFNLockChanged,
                                        NULL,CFNotificationSuspensionBehaviorDeliverImmediately);
        %init(KFNBlueLockGroup);
    }
}
