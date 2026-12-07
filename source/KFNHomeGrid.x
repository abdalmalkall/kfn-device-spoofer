#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#import <math.h>

@interface UIView (KFNGridMethods)
- (NSString *)iconLocation;
- (BOOL)isEditing;
- (id)icon;
- (NSString *)uniqueIdentifier;
- (NSString *)leafIdentifier;
- (NSUInteger)maximumIconCount;
- (CGPoint)originForIcon:(id)icon;
- (CGPoint)originForIconAtIndex:(NSUInteger)index;
@end

static NSString *const KFNGridKey = @"kfnHomeGridEnabled";
static NSString *const KFNGridSlots = @"placements";
static const void *KFNGridEditorKey = &KFNGridEditorKey;
static BOOL KFNGridEnabled;

static BOOL KFNGridIsRoot(UIView *view) {
    if (![view respondsToSelector:@selector(iconLocation)]) return NO;
    id region = [view iconLocation];
    return [region isKindOfClass:NSString.class] && [region hasPrefix:@"SBIconLocationRoot"];
}

static void KFNGridCollect(UIView *node, NSMutableArray<UIView *> *out, NSUInteger depth) {
    if (!depth) return;
    Class iconClass = NSClassFromString(@"SBIconView");
    Class listClass = NSClassFromString(@"SBIconListView");
    for (UIView *v in node.subviews) {
        if (v.hidden || !v.superview) continue;
        if (iconClass && [v isKindOfClass:iconClass]) {
            [out addObject:v];
        } else if (!listClass || ![v isKindOfClass:listClass]) {
            KFNGridCollect(v, out, depth - 1);
        }
    }
}

static id KFNGridIcon(UIView *view) {
    return [view respondsToSelector:@selector(icon)] ? [view icon] : nil;
}
static NSString *KFNGridIdentity(id icon) {
    id result = nil;
    if ([icon respondsToSelector:@selector(uniqueIdentifier)]) result = [icon uniqueIdentifier];
    if (![result isKindOfClass:NSString.class] && [icon respondsToSelector:@selector(leafIdentifier)])
        result = [icon leafIdentifier];
    return [result isKindOfClass:NSString.class] && [result length] && [result length] < 512 ? result : nil;
}

static NSUserDefaults *KFNGridStorage(void) {
    static NSUserDefaults *defaults;
    static dispatch_once_t once;
    dispatch_once(&once, ^{
        defaults = [[NSUserDefaults alloc] initWithSuiteName:@"com.roboa.ios26spoofer.homegrid"];
    });
    return defaults;
}

static CGPoint KFNGridPoint(UIView *view, UIView *list) {
    return [view.superview convertPoint:view.center toView:list];
}
static void KFNGridMove(UIView *view, UIView *list, CGPoint center) {
    if (view.superview) view.center = [list convertPoint:center toView:view.superview];
}
static CGFloat KFNGridDistance(CGPoint a, CGPoint b) {
    return hypot(a.x-b.x, a.y-b.y);
}

@interface KFNGridEditor : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UIView *list;
@property (nonatomic, strong) UIPanGestureRecognizer *pan;
@property (nonatomic, strong) NSMapTable<UIView *, NSValue *> *nativeCenters;
@property (nonatomic, strong) NSMapTable<UIView *, NSNumber *> *assigned;
@property (nonatomic, copy) NSArray<NSValue *> *slots;
@property (nonatomic, weak) UIView *moving;
@property (nonatomic) CGPoint dragOffset;
- (instancetype)initWithList:(UIView *)list;
- (void)restore;
- (void)apply;
- (void)drag:(UIPanGestureRecognizer *)pan;
@end

@implementation KFNGridEditor
- (instancetype)initWithList:(UIView *)list {
    if ((self = [super init])) {
        _list = list;
        _nativeCenters = [NSMapTable weakToStrongObjectsMapTable];
        _assigned = [NSMapTable weakToStrongObjectsMapTable];
        _pan = [[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(drag:)];
        _pan.minimumNumberOfTouches = 2;
        _pan.maximumNumberOfTouches = 2;
        _pan.delegate = self;
        [list addGestureRecognizer:_pan];
    }
    return self;
}
- (void)restore {
    UIView *list = self.list;
    for (UIView *view in self.nativeCenters.keyEnumerator.allObjects) {
        if (![view isDescendantOfView:list]) continue;
        NSValue *value = [self.nativeCenters objectForKey:view];
        if (value) KFNGridMove(view, list, value.CGPointValue);
    }
    [self.nativeCenters removeAllObjects];
}

- (NSUInteger)nearest:(CGPoint)point {
    NSUInteger result = NSNotFound;
    CGFloat distance = CGFLOAT_MAX;
    for (NSUInteger i = 0; i < self.slots.count; i++) {
        CGFloat d = KFNGridDistance(point, self.slots[i].CGPointValue);
        if (d < distance) { distance = d; result = i; }
    }
    return result;
}

- (void)apply {
    UIView *list = self.list;
    self.slots = @[];
    [self.assigned removeAllObjects];
    BOOL eligible = KFNGridEnabled && KFNGridIsRoot(list) &&
        list.window && list.bounds.size.width < list.bounds.size.height &&
        [list respondsToSelector:@selector(maximumIconCount)] &&
        [list respondsToSelector:@selector(originForIcon:)] &&
        [list respondsToSelector:@selector(originForIconAtIndex:)] &&
        [list respondsToSelector:@selector(isEditing)];
    self.pan.enabled = eligible && [list isEditing];
    if (!eligible) return;
    NSUInteger capacity = [list maximumIconCount];
    if (capacity < 2 || capacity > 64) return;
    NSMutableArray<UIView *> *icons = [NSMutableArray array];
    KFNGridCollect(list, icons, 5);
    if (!icons.count || icons.count > capacity) return;

    UIView *sample = icons.firstObject;
    id icon = KFNGridIcon(sample);
    if (!icon || !KFNGridIdentity(icon)) return;
    CGPoint center = KFNGridPoint(sample, list);
    CGPoint origin = [list originForIcon:icon];
    CGPoint delta = CGPointMake(center.x-origin.x, center.y-origin.y);
    if (!isfinite(delta.x) || !isfinite(delta.y) || fabs(delta.x) > 72 || fabs(delta.y) > 72) return;
    NSMutableArray *slots = [NSMutableArray arrayWithCapacity:capacity];
    for (NSUInteger i = 0; i < capacity; i++) {
        CGPoint p = [list originForIconAtIndex:i];
        p = CGPointMake(p.x+delta.x, p.y+delta.y);
        if (!isfinite(p.x) || !isfinite(p.y) || !CGRectContainsPoint(list.bounds, p)) return;
        for (NSValue *previous in slots) if (KFNGridDistance(previous.CGPointValue,p) < 35) return;
        [slots addObject:[NSValue valueWithCGPoint:p]];
    }
    self.slots = slots;
    // Map to the original grid first, or skip a layout we cannot represent safely.
    NSMapTable<UIView *, NSNumber *> *native = [NSMapTable weakToStrongObjectsMapTable];
    NSMutableIndexSet *nativeUsed = [NSMutableIndexSet indexSet];
    for (UIView *v in icons) {
        id vIcon = KFNGridIcon(v);
        CGSize size = v.bounds.size;
        if (!KFNGridIdentity(vIcon) || size.width > 100 || size.height > 110 ||
            size.width < 30 || size.height < 30) { self.slots = @[]; return; }
        CGPoint p = KFNGridPoint(v,list);
        NSUInteger index = [self nearest:p];
        if (index == NSNotFound || [nativeUsed containsIndex:index] ||
            KFNGridDistance(p, self.slots[index].CGPointValue) > 16) { self.slots = @[]; return; }
        [native setObject:@(index) forKey:v];
        [nativeUsed addIndex:index];
    }
    NSDictionary *saved = [KFNGridStorage() dictionaryForKey:KFNGridSlots];
    NSMutableIndexSet *taken = [NSMutableIndexSet indexSet];
    // Prefer explicit placements, then fit untouched icons around them.
    for (UIView *v in icons) {
        NSNumber *slot = saved[KFNGridIdentity(KFNGridIcon(v))];
        if (![slot isKindOfClass:NSNumber.class]) continue;
        NSUInteger i = slot.unsignedIntegerValue;
        if (i >= capacity || [taken containsIndex:i]) continue;
        [taken addIndex:i];
        [self.assigned setObject:slot forKey:v];
    }
    for (UIView *v in icons) {
        if ([self.assigned objectForKey:v]) continue;
        NSUInteger i = [native objectForKey:v].unsignedIntegerValue;
        if ([taken containsIndex:i]) {
            for (i = 0; i < capacity && [taken containsIndex:i]; i++) {}
        }
        if (i >= capacity) continue;
        [taken addIndex:i];
        [self.assigned setObject:@(i) forKey:v];
    }
    for (UIView *v in icons) {
        NSNumber *slot = [self.assigned objectForKey:v];
        if (!slot) continue;
        [self.nativeCenters setObject:[NSValue valueWithCGPoint:KFNGridPoint(v,list)] forKey:v];
        if (v != self.moving) KFNGridMove(v,list,self.slots[slot.unsignedIntegerValue].CGPointValue);
    }
}

- (UIView *)iconAt:(CGPoint)point {
    for (UIView *v in self.assigned.keyEnumerator.allObjects) {
        if (v.superview && CGRectContainsPoint([v convertRect:v.bounds toView:self.list],point)) return v;
    }
    return nil;
}
- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
    return self.slots.count && [self.list isEditing] &&
        [self iconAt:[gesture locationInView:self.list]] != nil;
}
- (void)drag:(UIPanGestureRecognizer *)pan {
    UIView *list = self.list;
    CGPoint p = [pan locationInView:list];
    if (pan.state == UIGestureRecognizerStateBegan) {
        self.moving = [self iconAt:p];
        if (self.moving) {
            CGPoint center = KFNGridPoint(self.moving,list);
            self.dragOffset = CGPointMake(center.x-p.x,center.y-p.y);
        }
        return;
    }
    UIView *moved = self.moving;
    if (!moved) return;
    if (pan.state == UIGestureRecognizerStateChanged) {
        KFNGridMove(moved,list,CGPointMake(p.x+self.dragOffset.x,p.y+self.dragOffset.y));
        return;
    }
    if (pan.state == UIGestureRecognizerStateEnded && self.slots.count) {
        CGPoint center = KFNGridPoint(moved,list);
        NSUInteger index = [self nearest:center];
        BOOL taken = NO;
        for (UIView *v in self.assigned.keyEnumerator.allObjects) {
            if (v != moved && [self.assigned objectForKey:v].unsignedIntegerValue == index) { taken = YES; break; }
        }
        NSString *identity = KFNGridIdentity(KFNGridIcon(moved));
        if (!taken && identity && index != NSNotFound &&
            KFNGridDistance(center,self.slots[index].CGPointValue) < 52) {
            NSMutableDictionary *saved = [[KFNGridStorage() dictionaryForKey:KFNGridSlots] mutableCopy] ?: [NSMutableDictionary dictionary];
            saved[identity] = @(index);
            [KFNGridStorage() setObject:saved forKey:KFNGridSlots];
        }
    }
    self.moving = nil;
    [list setNeedsLayout];
}
@end

static void KFNGridReload(void) {
    CFStringRef domain = CFSTR("com.roboa.ios26spoofer");
    CFPreferencesAppSynchronize(domain);
    KFNGridEnabled = CFPreferencesGetAppBooleanValue((__bridge CFStringRef)KFNGridKey, domain, NULL);
}
static void KFNGridDidChange(CFNotificationCenterRef center, void *observer,
                            CFStringRef name, const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{ KFNGridReload(); });
}

%group KFNHomeGridHooks
%hook SBIconListView
- (void)layoutSubviews {
    UIView *list = (UIView *)self;
    KFNGridEditor *editor = objc_getAssociatedObject(list, KFNGridEditorKey);
    [editor restore];
    %orig;
    if (!editor && KFNGridEnabled && KFNGridIsRoot(list)) {
        editor = [[KFNGridEditor alloc] initWithList:list];
        objc_setAssociatedObject(list,KFNGridEditorKey,editor,OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    [editor apply];
}
%end
%end

%ctor {
    @autoreleasepool {
        if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"]) return;
        if (NSProcessInfo.processInfo.operatingSystemVersion.majorVersion != 16) return;
        if (!NSClassFromString(@"SBIconListView")) return;
        KFNGridReload();
        CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
            KFNGridDidChange, CFSTR("com.roboa.ios26spoofer/preferences.changed"),
            NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
        %init(KFNHomeGridHooks);
    }
}
