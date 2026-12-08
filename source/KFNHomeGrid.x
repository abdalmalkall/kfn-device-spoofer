#import <UIKit/UIKit.h>
#import <CoreFoundation/CoreFoundation.h>
#import <objc/runtime.h>
#import <objc/message.h>
#import <math.h>
#import <stdlib.h>

typedef struct KFNIconGridDimensions {
    unsigned short columns;
    unsigned short rows;
} KFNIconGridDimensions;

@interface UIView (KFNGridMethods)
- (NSString *)iconLocation;
- (BOOL)isEditing;
- (id)icon;
- (NSString *)uniqueIdentifier;
- (NSString *)leafIdentifier;
- (NSString *)nodeIdentifier;
- (NSString *)applicationBundleID;
- (KFNIconGridDimensions)gridSizeForCurrentOrientation;
- (CGRect)iconLayoutRect;
- (NSUInteger)maximumIconCount;
- (CGPoint)originForIcon:(id)icon;
- (CGPoint)originForIconAtIndex:(NSUInteger)index;
@end

static NSString *const KFNGridKey = @"kfnHomeGridEnabled";
static BOOL KFNGridEnabled;
static BOOL KFNGridEditing;
static BOOL KFNGridSmartSwap = YES;
static NSHashTable<UIView *> *KFNGridViews;
static NSString *KFNGridLastRefreshToken;
static __weak UIView *KFNGridSelectedList;
static NSString *KFNGridSelectedIdentity;
static UIView *KFNGridSelectionOutline;
static __weak UIView *KFNGridDropList;
static UIView *KFNGridDropOutline;
static NSUInteger KFNGridDropCell = NSUIntegerMax;
static void KFNGridClearSelection(void);
static void KFNGridClearDropPreview(void);
static void KFNGridRefresh(UIView *list);
static void KFNGridRefreshAll(void);


// Bounded diagnostic snapshot: no icon names, identifiers, or saved placements.
static NSMutableDictionary<NSString *, NSString *> *KFNGridTraceSnapshot;
static BOOL KFNGridTracePending;
static void KFNGridTrace(NSString *key, NSString *value) {
    if (![NSThread isMainThread]) {
        dispatch_async(dispatch_get_main_queue(), ^{ KFNGridTrace(key,value); });
        return;
    }
    if (!KFNGridTraceSnapshot) KFNGridTraceSnapshot = [NSMutableDictionary dictionary];
    if ([KFNGridTraceSnapshot[key] isEqualToString:value]) return;
    KFNGridTraceSnapshot[key] = value;
    if (KFNGridTracePending) return;
    KFNGridTracePending = YES;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW,(int64_t)(0.3*NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        KFNGridTracePending = NO;
        CFStringRef domain = CFSTR("com.roboa.ios26spoofer");
        CFPreferencesSetAppValue(CFSTR("kfnGridDiagnosticSnapshot"),
            (__bridge CFDictionaryRef)[KFNGridTraceSnapshot copy],domain);
        CFPreferencesAppSynchronize(domain);
    });
}

static BOOL KFNGridIsRoot(UIView *view) {
    if ([view respondsToSelector:@selector(iconLocation)]) {
        id region = [view iconLocation];
        if ([region isKindOfClass:NSString.class]) return [region hasPrefix:@"SBIconLocationRoot"];
    }
    Class root = NSClassFromString(@"SBRootIconListView");
    return root && [view isKindOfClass:root];
}

static NSString *KFNGridIdentity(id icon) {
    id result = nil;
    if ([icon respondsToSelector:@selector(uniqueIdentifier)]) result = [icon uniqueIdentifier];
    if (![result isKindOfClass:NSString.class] && [icon respondsToSelector:@selector(leafIdentifier)])
        result = [icon leafIdentifier];
    if (![result isKindOfClass:NSString.class] && [icon respondsToSelector:@selector(applicationBundleID)])
        result = [icon applicationBundleID];
    if (![result isKindOfClass:NSString.class] && [icon respondsToSelector:@selector(nodeIdentifier)])
        result = [icon nodeIdentifier];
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

static void KFNGridReload(void) {
    CFStringRef domain = CFSTR("com.roboa.ios26spoofer");
    CFPreferencesAppSynchronize(domain);
    BOOL previousEnabled = KFNGridEnabled;
    BOOL previousSwap = KFNGridSmartSwap;
    KFNGridEnabled = CFPreferencesGetAppBooleanValue((__bridge CFStringRef)KFNGridKey, domain, NULL);
    Boolean present = false;
    BOOL swap = CFPreferencesGetAppBooleanValue(CFSTR("kfnHomeGridSmartSwap"), domain, &present);
    KFNGridSmartSwap = present ? swap : YES;
    NSString *token = CFBridgingRelease(CFPreferencesCopyAppValue(CFSTR("kfnGridRefreshToken"), domain));
    if (![token isKindOfClass:NSString.class]) token = @"";
    BOOL forced = KFNGridLastRefreshToken && ![KFNGridLastRefreshToken isEqualToString:token];
    KFNGridLastRefreshToken = [token copy];
    [KFNGridStorage() synchronize];
    if (!KFNGridEnabled) {
        KFNGridClearSelection();
        KFNGridClearDropPreview();
    }
    KFNGridTrace(@"enabled",KFNGridEnabled ? @"yes" : @"no");
    KFNGridTrace(@"swap",KFNGridSmartSwap ? @"yes" : @"no");
    if (previousEnabled != KFNGridEnabled || previousSwap != KFNGridSmartSwap || forced)
        KFNGridRefreshAll();
}
static void KFNGridDidChange(CFNotificationCenterRef center, void *observer,
                            CFStringRef name, const void *object, CFDictionaryRef info) {
    dispatch_async(dispatch_get_main_queue(), ^{ KFNGridReload(); });
}


// Re-map native cell indexes only for original, single-cell home-screen icons.
// Widgets, external drags, and non-root pages retain stock behavior.
@interface NSObject (KFNNativeGrid)
- (NSArray *)icons;
- (id)model;
- (KFNIconGridDimensions)gridSize;
- (NSUInteger)iconIndexForGridCellIndex:(NSUInteger)cell;
- (void)setIconIndex:(NSUInteger)index forGridCellIndex:(NSUInteger)cell;
- (void)setGridCellIndex:(NSUInteger)cell forIconIndex:(NSUInteger)index;
- (void)clearAllIconAndGridCellIndexes;
@end

static NSString *const KFNNativeSlots = @"nativePortraitSlots";
static NSString *const KFNUndoSlots = @"nativePortraitSlotsUndo";
static const void *KFNRootListKey = &KFNRootListKey;
static const NSUInteger KFNEmpty = NSUIntegerMax;

@interface KFNNativePage : NSObject
@property (nonatomic, weak) UIView *view;
@property (nonatomic, copy) NSArray<NSString *> *identityAtCell;
@property (nonatomic) KFNIconGridDimensions size;
@end
@implementation KFNNativePage
@end

static KFNNativePage *KFNPage(id model) {
    return model ? objc_getAssociatedObject(model, KFNRootListKey) : nil;
}
static BOOL KFNPortrait(UIView *list) {
    UIInterfaceOrientation orientation = list.window.windowScene.interfaceOrientation;
    if (UIInterfaceOrientationIsPortrait(orientation)) return YES;
    if (UIInterfaceOrientationIsLandscape(orientation)) return NO;
    // SpringBoard may report Unknown when it first builds icon pages after a respring.
    CGRect bounds = list.window ? list.window.bounds : UIScreen.mainScreen.bounds;
    return CGRectGetWidth(bounds) > 0 && CGRectGetHeight(bounds) > CGRectGetWidth(bounds);
}
static id KFNModel(UIView *list) {
    return [list respondsToSelector:@selector(model)] ? [list model] : nil;
}
static void KFNRegisterList(UIView *list) {
    if (!KFNGridIsRoot(list)) return;
    id model = KFNModel(list);
    if (!model) return;
    KFNNativePage *page = KFNPage(model);
    if (!page) {
        page = [KFNNativePage new];
        objc_setAssociatedObject(model, KFNRootListKey, page, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    }
    page.view = list;
    if (!KFNGridViews) KFNGridViews = [NSHashTable weakObjectsHashTable];
    [KFNGridViews addObject:list];
}


@interface KFNGridTransfer : NSObject
@property (nonatomic, weak) id model;
@property (nonatomic, weak) UIView *list;
@property (nonatomic, strong) id placeholder;
@property (nonatomic, copy) NSString *identity;
@property (nonatomic, copy) NSArray<NSString *> *cells;
@property (nonatomic) KFNIconGridDimensions size;
@property (nonatomic) NSUInteger candidate;
@property (nonatomic) CFAbsoluteTime lastTargetAt;
@property (nonatomic, weak) id<UIDropSession> dropSession;
@property (nonatomic) BOOL returnedToModel;
@property (nonatomic) BOOL approvedMove;
@property (nonatomic) BOOL didSave;
@end
@implementation KFNGridTransfer
@end
static KFNGridTransfer *KFNTransfer;

static BOOL KFNIsPlaceholder(id icon) {
    Class kind = NSClassFromString(@"SBPlaceholderIcon");
    return kind && [icon isKindOfClass:kind];
}

// Save a single reversible move while keeping the stock SpringBoard layout untouched.
static BOOL KFNGridCommitSlots(NSDictionary<NSString *, NSNumber *> *proposed, NSString *action) {
    if (!proposed || proposed.count > 512) return NO;
    NSUserDefaults *storage = KFNGridStorage();
    NSDictionary *before = [storage dictionaryForKey:KFNNativeSlots];
    if ([before isEqualToDictionary:proposed]) return NO;
    [storage setObject:before ?: @{} forKey:KFNUndoSlots];
    [storage setObject:proposed forKey:KFNNativeSlots];
    [storage synchronize];
    KFNGridTrace(@"move", action);
    return YES;
}
// Persist the virtual destination independently of UIKit's native drop operation.
// A successful UIKit drop is NOT required because iOS 16 compacts Home Screen icons.
static BOOL KFNGridCommitRelease(KFNGridTransfer *transfer, NSString *reason) {
    if (!KFNGridEnabled || !transfer || transfer != KFNTransfer || transfer.didSave) return NO;
    UIView *list = transfer.list;
    id model = transfer.model;
    NSUInteger destination = transfer.candidate;
    NSUInteger source = [transfer.cells indexOfObject:transfer.identity];
    if (!list || !model || KFNModel(list) != model || !KFNGridIsRoot(list) ||
        !KFNPortrait(list) || !transfer.identity.length ||
        destination >= transfer.cells.count ||
        transfer.cells[destination].length || source >= transfer.cells.count ||
        destination == source || transfer.lastTargetAt <= 0 ||
        (!transfer.dropSession && CFAbsoluteTimeGetCurrent() - transfer.lastTargetAt > 1.25)) {
        KFNGridTrace(@"commit", @"invalid-or-stale-target");
        return NO;
    }
    // The icon may still be an SBPlaceholderIcon. Saving while it is in transit
    // is intentional; the saved cell is applied once native SpringBoard restores it.
    transfer.didSave = YES;
    KFNTransfer = nil;
    KFNGridClearDropPreview();
    NSMutableDictionary *slots = [[KFNGridStorage() dictionaryForKey:KFNNativeSlots] mutableCopy];
    if (!slots) slots = [NSMutableDictionary dictionary];
    slots[transfer.identity] = @(destination);
    BOOL changed = KFNGridCommitSlots(slots, @"release-committed");
    KFNGridTrace(@"commit", reason);
    KFNGridTrace(@"saved", changed ? @"yes" : @"already-saved");
    KFNGridRefresh(list);
    // Native UIKit can animate a rejected drop to the old position after the
    // touch ends, so a second forced layout is required after that animation.
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.48 * NSEC_PER_SEC)),
                   dispatch_get_main_queue(), ^{
        if (KFNGridEnabled && KFNModel(list) == model) KFNGridRefresh(list);
    });
    return YES;
}

static void KFNNativeRemap(id model, id info, KFNIconGridDimensions size) {
    KFNNativePage *page = KFNPage(model);
    UIView *list = page.view;
    if (!KFNGridEnabled || !list || !KFNPortrait(list)) return;
    page.identityAtCell = nil;
    if (!info || ![model respondsToSelector:@selector(icons)] ||
        ![info respondsToSelector:@selector(gridSize)] ||
        ![info respondsToSelector:@selector(iconIndexForGridCellIndex:)] ||
        ![info respondsToSelector:@selector(clearAllIconAndGridCellIndexes)] ||
        ![info respondsToSelector:@selector(setGridCellIndex:forIconIndex:)] ||
        ![info respondsToSelector:@selector(setIconIndex:forGridCellIndex:)]) {
        KFNGridTrace(@"layout", @"native-grid-api-missing");
        return;
    }
    KFNIconGridDimensions actual = [info gridSize];
    if (size.columns != actual.columns || size.rows != actual.rows ||
        size.columns < 2 || size.columns > 8 || size.rows < 2 || size.rows > 10) {
        KFNGridTrace(@"layout", @"unsupported-grid-size");
        return;
    }
    NSUInteger count = (NSUInteger)size.columns * size.rows;
    NSArray *icons = [model icons];
    if (icons.count > count || !icons.count) {
        KFNGridTrace(@"layout", @"empty-or-overfull-page");
        return;
    }
    NSMutableArray<NSNumber *> *base = [NSMutableArray arrayWithCapacity:count];
    NSMutableArray<NSString *> *names = [NSMutableArray arrayWithCapacity:icons.count];
    NSMutableSet *unique = [NSMutableSet set];
    Class placeholder = NSClassFromString(@"SBPlaceholderIcon");
    for (id icon in icons) {
        BOOL temporary = placeholder && [icon isKindOfClass:placeholder];
        BOOL tracked = temporary && KFNTransfer.model == model && KFNTransfer.placeholder == icon;
        NSString *identity = tracked ? KFNTransfer.identity : KFNGridIdentity(icon);
        if (!identity || (temporary && !tracked) || [unique containsObject:identity]) {
            KFNGridTrace(@"layout", @"placeholder-or-identity-unsupported");
            return;
        }
        [names addObject:identity];
        [unique addObject:identity];
    }
    NSMutableIndexSet *seen = [NSMutableIndexSet indexSet];
    for (NSUInteger cell = 0; cell < count; cell++) {
        NSUInteger index = [info iconIndexForGridCellIndex:cell];
        if (index >= icons.count) { [base addObject:@(KFNEmpty)]; continue; }
        if ([seen containsIndex:index]) {
            KFNGridTrace(@"layout", @"native-skipped-multi-cell");
            return;
        }
        [seen addIndex:index];
        [base addObject:@(index)];
    }
    if (seen.count != icons.count) {
        KFNGridTrace(@"layout", @"native-grid-missing-icons");
        return;
    }

    // Place saved icons first. Stock iOS may consider a visibly empty custom
    // cell occupied, so checking the original map would lose the placement.
    NSMutableArray<NSNumber *> *map = [NSMutableArray arrayWithCapacity:count];
    for (NSUInteger cell = 0; cell < count; cell++) [map addObject:@(KFNEmpty)];
    NSMutableIndexSet *placed = [NSMutableIndexSet indexSet];
    NSDictionary *saved = [KFNGridStorage() dictionaryForKey:KFNNativeSlots];
    for (NSUInteger index = 0; index < icons.count; index++) {
        BOOL inTransit = KFNTransfer.model == model && KFNTransfer.placeholder == icons[index];
        NSNumber *wanted = inTransit && KFNTransfer.candidate < count ?
            @(KFNTransfer.candidate) : saved[names[index]];
        if (![wanted isKindOfClass:NSNumber.class]) continue;
        NSUInteger cell = wanted.unsignedIntegerValue;
        if (cell >= count || map[cell].unsignedIntegerValue != KFNEmpty) continue;
        map[cell] = @(index);
        [placed addIndex:index];
    }

    // Unpinned icons retain their native cells unless a pinned app owns one.
    // If displaced, choose the nearest free grid cell; never compact the whole
    // page toward the first cell (which made unrelated icons jump around).
    for (NSUInteger original = 0; original < count; original++) {
        NSUInteger index = base[original].unsignedIntegerValue;
        if (index == KFNEmpty || [placed containsIndex:index]) continue;
        NSUInteger cell = original;
        if (map[cell].unsignedIntegerValue != KFNEmpty) {
            cell = KFNEmpty;
            NSUInteger bestDistance = NSUIntegerMax;
            for (NSUInteger candidate = 0; candidate < count; candidate++) {
                if (map[candidate].unsignedIntegerValue != KFNEmpty) continue;
                NSUInteger originalCol = original % size.columns;
                NSUInteger originalRow = original / size.columns;
                NSUInteger newCol = candidate % size.columns;
                NSUInteger newRow = candidate / size.columns;
                NSUInteger distance = (NSUInteger)labs((long)originalCol - (long)newCol) +
                                      (NSUInteger)labs((long)originalRow - (long)newRow);
                if (distance < bestDistance) {
                    cell = candidate;
                    bestDistance = distance;
                }
            }
        }
        if (cell == KFNEmpty) return;
        map[cell] = @(index);
        [placed addIndex:index];
    }
    if (placed.count != icons.count) {
        KFNGridTrace(@"layout", @"native-grid-not-all-placed");
        return;
    }
    if (![map isEqualToArray:base]) {
        KFNGridTrace(@"map", @"custom-grid-applied");
        [info clearAllIconAndGridCellIndexes];
        for (NSUInteger cell = 0; cell < count; cell++) {
            NSUInteger index = map[cell].unsignedIntegerValue;
            if (index == KFNEmpty) continue;
            [info setIconIndex:index forGridCellIndex:cell];
            [info setGridCellIndex:cell forIconIndex:index];
        }
    } else {
        KFNGridTrace(@"map", @"native-grid-unchanged");
    }
    NSMutableArray<NSString *> *identities = [NSMutableArray arrayWithCapacity:count];
    for (NSNumber *index in map)
        [identities addObject:index.unsignedIntegerValue == KFNEmpty ? @"" : names[index.unsignedIntegerValue]];
    page.size = size;
    page.identityAtCell = identities;
    KFNGridTrace(@"layout", @"native-grid-ready");
}

static NSUInteger KFNCellAtPoint(UIView *list, CGPoint point, KFNIconGridDimensions size) {
    if (!size.columns || !size.rows || ![list respondsToSelector:@selector(iconLayoutRect)]) return KFNEmpty;
    CGRect rect = [list iconLayoutRect];
    if (CGRectIsEmpty(rect) || CGRectGetWidth(rect) <= 0 || CGRectGetHeight(rect) <= 0) return KFNEmpty;
    CGFloat width = CGRectGetWidth(rect) / size.columns;
    CGFloat height = CGRectGetHeight(rect) / size.rows;
    // A finger slightly beyond the visual edge of the last row/column still
    // counts as that outer cell. Never capture a point outside the list view.
    CGRect hitRect = CGRectInset(rect, -width * 0.18, -height * 0.18);
    if (!CGRectContainsPoint(list.bounds, point) || !CGRectContainsPoint(hitRect, point))
        return KFNEmpty;
    CGFloat x = fmin(CGRectGetMaxX(rect) - 0.001, fmax(CGRectGetMinX(rect), point.x));
    CGFloat y = fmin(CGRectGetMaxY(rect) - 0.001, fmax(CGRectGetMinY(rect), point.y));
    NSUInteger col = (NSUInteger)((x - CGRectGetMinX(rect)) / width);
    NSUInteger row = (NSUInteger)((y - CGRectGetMinY(rect)) / height);
    if (col >= size.columns || row >= size.rows) return KFNEmpty;
    return row * size.columns + col;
}


static void KFNGridClearSelection(void) {
    [KFNGridSelectionOutline removeFromSuperview];
    KFNGridSelectionOutline = nil;
    KFNGridSelectedIdentity = nil;
    KFNGridSelectedList = nil;
}

static void KFNGridClearDropPreview(void) {
    [KFNGridDropOutline removeFromSuperview];
    KFNGridDropOutline = nil;
    KFNGridDropList = nil;
    KFNGridDropCell = NSUIntegerMax;
}
static void KFNGridShowDropPreview(UIView *list, NSUInteger cell, KFNIconGridDimensions size) {
    if (!list || cell == NSUIntegerMax) {
        KFNGridClearDropPreview();
        return;
    }
    if (KFNGridDropList == list && KFNGridDropCell == cell) return;
    KFNGridClearDropPreview();
    if (![list respondsToSelector:@selector(iconLayoutRect)] || !size.columns || !size.rows) return;
    CGRect grid = [list iconLayoutRect];
    if (CGRectIsEmpty(grid)) return;
    CGFloat width = CGRectGetWidth(grid) / size.columns;
    CGFloat height = CGRectGetHeight(grid) / size.rows;
    CGRect frame = CGRectInset(CGRectMake(CGRectGetMinX(grid) + (cell % size.columns) * width,
        CGRectGetMinY(grid) + (cell / size.columns) * height, width, height), 4, 4);
    UIView *outline = [[UIView alloc] initWithFrame:frame];
    outline.userInteractionEnabled = NO;
    outline.backgroundColor = [UIColor colorWithRed:0.12 green:0.82 blue:0.68 alpha:0.10];
    outline.layer.borderWidth = 1.5;
    outline.layer.borderColor = [UIColor colorWithRed:0.12 green:0.82 blue:0.68 alpha:0.90].CGColor;
    outline.layer.cornerRadius = 12;
    [list addSubview:outline];
    KFNGridDropOutline = outline;
    KFNGridDropList = list;
    KFNGridDropCell = cell;
}

// Layout invalidation must reach the icon layout, not only UIView's layer layout.
// Work is scheduled outside of the active drop/layout call to avoid recursion.
static void KFNGridRefresh(UIView *list) {
    if (!list) return;
    dispatch_async(dispatch_get_main_queue(), ^{
        if (![list respondsToSelector:@selector(layoutIconsIfNeeded)]) return;
        // Force the model to invalidate its cached grid-cell mapping. Griddy
        // uses the icons setter as part of its layout process; using the same
        // icon array preserves order but forces a model/layout update on iOS 16.
        id model = KFNModel(list);
        SEL setIcons = NSSelectorFromString(@"setIcons:");
        static BOOL updatingModel = NO;
        if (!updatingModel && KFNGridEnabled && model &&
            [model respondsToSelector:@selector(icons)] &&
            [model respondsToSelector:setIcons] && !KFNTransfer) {
            NSArray *icons = [model icons];
            BOOL hasPlaceholder = NO;
            if ([icons isKindOfClass:NSArray.class]) {
                for (id icon in icons) {
                    if (KFNIsPlaceholder(icon)) { hasPlaceholder = YES; break; }
                }
            }
            // Avoid touching the model during SpringBoard's placeholder swap;
            // a later refresh runs once the original icon has returned.
            if ([icons isKindOfClass:NSArray.class] && !hasPlaceholder) {
                updatingModel = YES;
                ((void (*)(id, SEL, id))objc_msgSend)(model, setIcons, icons);
                updatingModel = NO;
                KFNGridTrace(@"model", @"icons-layout-invalidated");
            } else if (hasPlaceholder) {
                KFNGridTrace(@"model", @"waiting-for-placeholder");
            }
        }
        SEL invalidate = NSSelectorFromString(@"setNeedsLayoutIcons");
        if ([list respondsToSelector:invalidate])
            ((void (*)(id, SEL))objc_msgSend)(list, invalidate);
        [list setNeedsLayout];
        SEL layoutNow = NSSelectorFromString(@"layoutIconsNow");
        if ([list respondsToSelector:layoutNow])
            ((void (*)(id, SEL))objc_msgSend)(list, layoutNow);
        else
            ((void (*)(id, SEL))objc_msgSend)(list, @selector(layoutIconsIfNeeded));
        KFNGridTrace(@"refresh", @"icons-relayout-requested");
    });
}

static void KFNGridRefreshAll(void) {
    for (UIView *list in [KFNGridViews allObjects]) {
        if (list.window && KFNGridIsRoot(list)) KFNGridRefresh(list);
    }
}

static BOOL KFNGridIsEditingList(UIView *list) {
    if (KFNGridEditing) return YES;
    SEL editing = @selector(isEditing);
    if ([list respondsToSelector:editing] &&
        ((BOOL (*)(id, SEL))objc_msgSend)(list, editing)) return YES;
    Class controllerClass = NSClassFromString(@"SBIconController");
    SEL shared = NSSelectorFromString(@"sharedInstance");
    if (![controllerClass respondsToSelector:shared]) return NO;
    id controller = ((id (*)(id, SEL))objc_msgSend)(controllerClass, shared);
    if ([controller respondsToSelector:editing])
        return ((BOOL (*)(id, SEL))objc_msgSend)(controller, editing);
    SEL getter = NSSelectorFromString(@"iconManager");
    if (![controller respondsToSelector:getter]) return NO;
    id manager = ((id (*)(id, SEL))objc_msgSend)(controller, getter);
    return [manager respondsToSelector:editing] ?
        ((BOOL (*)(id, SEL))objc_msgSend)(manager, editing) : NO;
}

static void KFNGridShowSelection(UIView *list, NSUInteger cell, KFNIconGridDimensions size) {
    [KFNGridSelectionOutline removeFromSuperview];
    if (![list respondsToSelector:@selector(iconLayoutRect)] || !size.columns || !size.rows) return;
    CGRect grid = [list iconLayoutRect];
    if (CGRectIsEmpty(grid)) return;
    CGFloat width = CGRectGetWidth(grid) / size.columns;
    CGFloat height = CGRectGetHeight(grid) / size.rows;
    CGRect frame = CGRectInset(CGRectMake(CGRectGetMinX(grid) + (cell % size.columns) * width,
        CGRectGetMinY(grid) + (cell / size.columns) * height, width, height), 3, 3);
    UIView *outline = [[UIView alloc] initWithFrame:frame];
    outline.userInteractionEnabled = NO;
    outline.backgroundColor = UIColor.clearColor;
    outline.layer.borderWidth = 2.0;
    outline.layer.borderColor = [UIColor colorWithRed:0.15 green:0.87 blue:0.74 alpha:0.95].CGColor;
    outline.layer.cornerRadius = 12.0;
    [list addSubview:outline];
    KFNGridSelectionOutline = outline;
}

@interface KFNGridTapHandler : NSObject <UIGestureRecognizerDelegate>
@property (nonatomic, weak) UIView *list;
- (void)tap:(UITapGestureRecognizer *)recognizer;
@end
@implementation KFNGridTapHandler
- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
    UIView *list = self.list;
    return KFNGridEnabled && list && KFNGridIsRoot(list) && KFNPortrait(list) &&
        KFNGridIsEditingList(list) && KFNPage(KFNModel(list)).identityAtCell.count > 0;
}
- (void)tap:(UITapGestureRecognizer *)recognizer {
    if (recognizer.state != UIGestureRecognizerStateRecognized || !KFNGridEnabled) return;
    UIView *list = self.list;
    if (!list || !KFNPortrait(list) || !KFNGridIsEditingList(list) || KFNTransfer) return;
    id model = KFNModel(list);
    KFNNativePage *page = KFNPage(model);
    if (!page || page.view != list || !page.identityAtCell.count) return;
    NSUInteger cell = KFNCellAtPoint(list, [recognizer locationInView:list], page.size);
    if (cell >= page.identityAtCell.count) return;
    NSString *identity = page.identityAtCell[cell];
    if (identity.length) {
        if (KFNGridSelectedList == list && [KFNGridSelectedIdentity isEqualToString:identity]) {
            KFNGridClearSelection();
            KFNGridTrace(@"tap", @"deselected");
            return;
        }
        // When smart mode is enabled, selecting a second occupied cell swaps
        // both icons without passing through iOS's folder/reflow behavior.
        if (KFNGridSmartSwap && KFNGridSelectedList == list &&
            KFNGridSelectedIdentity.length && ![KFNGridSelectedIdentity isEqualToString:identity]) {
            NSUInteger sourceCell = [page.identityAtCell indexOfObject:KFNGridSelectedIdentity];
            if (sourceCell < page.identityAtCell.count) {
                NSMutableDictionary *slots = [[KFNGridStorage() dictionaryForKey:KFNNativeSlots] mutableCopy];
                if (!slots) slots = [NSMutableDictionary dictionary];
                slots[KFNGridSelectedIdentity] = @(cell);
                slots[identity] = @(sourceCell);
                BOOL changed = KFNGridCommitSlots(slots, @"smart-swap");
                KFNGridClearSelection();
                if (changed) KFNGridRefresh(list);
                KFNGridTrace(@"tap", @"smart-swap");
                return;
            }
        }
        KFNGridClearSelection();
        KFNGridSelectedList = list;
        KFNGridSelectedIdentity = [identity copy];
        KFNGridShowSelection(list, cell, page.size);
        KFNGridTrace(@"tap", @"icon-selected");
        return;
    }
    if (KFNGridSelectedList != list || !KFNGridSelectedIdentity.length) {
        KFNGridTrace(@"tap", @"empty-cell-no-selection");
        return;
    }
    BOOL found = NO;
    for (id icon in [model icons]) {
        if (!KFNIsPlaceholder(icon) &&
            [KFNGridSelectedIdentity isEqualToString:KFNGridIdentity(icon)]) {
            found = YES;
            break;
        }
    }
    if (!found) {
        KFNGridClearSelection();
        KFNGridTrace(@"tap", @"selection-stale");
        return;
    }
    NSMutableDictionary *slots = [[KFNGridStorage() dictionaryForKey:KFNNativeSlots] mutableCopy];
    if (!slots) slots = [NSMutableDictionary dictionary];
    slots[KFNGridSelectedIdentity] = @(cell);
    BOOL changed = KFNGridCommitSlots(slots, @"tap-to-empty-cell");
    KFNGridClearSelection();
    KFNGridTrace(@"tap", @"empty-cell-saved");
    if (changed) KFNGridRefresh(list);
}
@end

static const void *KFNTapHandlerKey = &KFNTapHandlerKey;
static void KFNGridInstallTapHandler(UIView *list) {
    if (!KFNGridEnabled || !KFNGridIsRoot(list) ||
        objc_getAssociatedObject(list, KFNTapHandlerKey)) return;
    KFNGridTapHandler *handler = [KFNGridTapHandler new];
    handler.list = list;
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:handler action:@selector(tap:)];
    tap.delegate = handler;
    // Don't steal touches from SpringBoard's own drag-and-drop controls.
    tap.cancelsTouchesInView = NO;
    tap.numberOfTapsRequired = 1;
    [list addGestureRecognizer:tap];
    objc_setAssociatedObject(list, KFNTapHandlerKey, handler, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
    KFNGridTrace(@"gesture", @"tap-handler-installed");
}

%group KFNHomeGridHooks
%hook SBIconListView
- (void)layoutSubviews {
    KFNRegisterList((UIView *)self);
    KFNGridInstallTapHandler((UIView *)self);
    %orig;
}
- (void)layoutIconsIfNeeded {
    KFNRegisterList((UIView *)self);
    KFNGridInstallTapHandler((UIView *)self);
    %orig;
}
%end

%hook SBHIconManager
- (BOOL)isEditing {
    BOOL editing = %orig;
    if ([NSThread isMainThread] && editing != KFNGridEditing) {
        KFNGridEditing = editing;
        KFNGridTrace(@"editing", editing ? @"yes" : @"no");
        if (!editing) KFNGridClearSelection();
    }
    return editing;
}
%end

%hook SBIconListModel
- (id)gridCellInfoForGridSize:(KFNIconGridDimensions)size options:(NSUInteger)options {
    id info = %orig;
    if ([NSThread isMainThread]) KFNNativeRemap(self, info, size);
    return info;
}
- (id)replaceIcon:(id)oldIcon withIcon:(id)newIcon options:(NSUInteger)options {
    if (!KFNGridEnabled || ![NSThread isMainThread]) return %orig;
    KFNGridClearSelection();
    KFNNativePage *page = KFNPage(self);
    UIView *list = page.view;
    if (!list || !KFNPortrait(list)) return %orig;
    KFNGridTransfer *transfer = KFNTransfer;
    if (!KFNIsPlaceholder(oldIcon) && KFNIsPlaceholder(newIcon)) {
        NSString *identity = KFNGridIdentity(oldIcon);
        if (identity && [page.identityAtCell containsObject:identity]) {
            transfer = [KFNGridTransfer new];
            transfer.model = self;
            transfer.list = list;
            transfer.placeholder = newIcon;
            transfer.identity = identity;
            transfer.cells = [page.identityAtCell copy];
            transfer.size = page.size;
            transfer.candidate = KFNEmpty;
            transfer.lastTargetAt = 0;
            KFNTransfer = transfer;
            KFNGridTrace(@"drag", @"native-placeholder-created");
        }
    } else if (transfer.model == self && oldIcon == transfer.placeholder &&
               KFNIsPlaceholder(newIcon)) {
        transfer.placeholder = newIcon;
    }
    BOOL ending = transfer.model == self && oldIcon == transfer.placeholder &&
        !KFNIsPlaceholder(newIcon) && [transfer.identity isEqualToString:KFNGridIdentity(newIcon)];
    id result = %orig;
    if (ending && transfer == KFNTransfer) {
        transfer.returnedToModel = YES;
        KFNGridTrace(@"drag", @"icon-returned-to-model");
        // If UIKit never sends a drag-end callback, the real icon's return can
        // confirm a very recent green target. No source-model mutation occurs.
        dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.08 * NSEC_PER_SEC)),
                       dispatch_get_main_queue(), ^{
            if (KFNTransfer != transfer) return;
            id<UIDropSession> session = transfer.dropSession;
            if (session && transfer.list) {
                NSUInteger observed = KFNCellAtPoint(transfer.list,
                    [session locationInView:transfer.list], transfer.size);
                if (observed != transfer.candidate) transfer.candidate = KFNEmpty;
            }
            if (!KFNGridCommitRelease(transfer, @"icon-return-fallback")) {
                KFNGridTrace(@"release", @"icon-return-without-target");
                KFNTransfer = nil;
                KFNGridClearDropPreview();
            }
        });
    }
    return result;
}
%end
// A touch ending on the highlighted cell provides a reliable signal even
// when iOS 16 omits SBIconView's drag-end callbacks after a rejected drop.
%hook UIApplication
- (void)sendEvent:(UIEvent *)event {
    // UIKit can cancel the view's original touch when it takes ownership of a
    // drag. This is not a drop; only a real lift over the preview can commit.
    KFNGridTransfer *transfer = KFNTransfer;
    if ([NSThread isMainThread] && transfer && KFNGridEnabled &&
        event.type == UIEventTypeTouches && event.allTouches.count == 1) {
        UITouch *touch = event.allTouches.anyObject;
        UIView *list = transfer.list;
        if (touch.phase == UITouchPhaseEnded && list.window &&
            touch.window == list.window && KFNModel(list) == transfer.model) {
            NSUInteger cell = KFNCellAtPoint(list, [touch locationInView:list], transfer.size);
            if (cell == transfer.candidate && cell < transfer.cells.count &&
                !transfer.cells[cell].length) {
                KFNGridCommitRelease(transfer, @"finger-lift-commit");
            }
        }
    }
    %orig;
}
%end

%hook SBIconController
- (BOOL)iconManager:(id)manager canAcceptDropInSession:(id<UIDropSession>)session inIconListView:(UIView *)list {
    BOOL allowed = %orig;
    KFNGridTransfer *transfer = KFNTransfer;
    if (KFNGridEnabled && transfer && !transfer.returnedToModel && !transfer.approvedMove) {
        // Stock iOS can reject an otherwise empty destination because it tries
        // to compact icons toward the start of a page. Treat a genuine empty
        // root cell on the SAME page as a valid local move.
        NSUInteger destination = KFNEmpty;
        if (transfer.list == list && KFNGridIsRoot(list) &&
            KFNPortrait(list) && session.items.count == 1) {
            NSUInteger cell = KFNCellAtPoint(list, [session locationInView:list], transfer.size);
            if (cell < transfer.cells.count && !transfer.cells[cell].length)
                destination = cell;
        }
        if (transfer.candidate != destination) {
            transfer.candidate = destination;
            KFNGridShowDropPreview(list, destination, transfer.size);
            KFNGridTrace(@"drag", destination == KFNEmpty ?
                @"not-over-empty-cell" : @"empty-cell-target");
        }
        // The native iOS drop can end without invoking SBIconView's finish
        // callback; record when this target was actually observed so that the
        // placeholder-return fallback cannot commit an old hover location.
        transfer.lastTargetAt = destination == KFNEmpty ? 0 : CFAbsoluteTimeGetCurrent();
        transfer.dropSession = destination == KFNEmpty ? nil : session;
        if (destination != KFNEmpty) return YES;
    }
    return allowed;
}
%end
%hook SBIconView
- (void)dragInteraction:(UIDragInteraction *)interaction session:(id<UIDragSession>)session willEndWithOperation:(UIDropOperation)operation {
    KFNGridTransfer *transfer = KFNTransfer;
    if (transfer && KFNGridEnabled) {
        KFNGridTrace(@"finish", @"delegate-invoked");
        NSUInteger cell = KFNCellAtPoint(transfer.list,
                                         [session locationInView:transfer.list],
                                         transfer.size);
        if ((operation == UIDropOperationMove || operation == UIDropOperationCancel) &&
            cell == transfer.candidate && cell < transfer.cells.count &&
            !transfer.cells[cell].length) {
            KFNGridCommitRelease(transfer, @"drag-delegate-commit");
        } else {
            KFNGridTrace(@"finish", @"drag-delegate-not-over-target");
        }
    }
    %orig;
}

%end
%end


 // SpringBoardHome classes may be registered after tweak construction. Install
 // hooks only when they're present, without discarding the preference observer.
static void KFNInstallGridHooks(NSUInteger retriesLeft) {
    static BOOL installed;
    if (installed) return;
    if (!NSClassFromString(@"SBIconListView") || !NSClassFromString(@"SBIconListModel") ||
        !NSClassFromString(@"SBIconView") || !NSClassFromString(@"SBIconController") ||
        !NSClassFromString(@"SBPlaceholderIcon") || !NSClassFromString(@"SBHIconManager")) {
        KFNGridTrace(@"hook", retriesLeft ? @"waiting-for-springboard-home" : @"springboard-home-unavailable");
        if (retriesLeft) {
            dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.5 * NSEC_PER_SEC)),
                           dispatch_get_main_queue(), ^{ KFNInstallGridHooks(retriesLeft - 1); });
        }
        return;
    }
    installed = YES;
    %init(KFNHomeGridHooks);
    KFNGridTrace(@"hook", @"initialized");
}

%ctor {
    @autoreleasepool {
        if (![NSBundle.mainBundle.bundleIdentifier isEqualToString:@"com.apple.springboard"] ||
            NSProcessInfo.processInfo.operatingSystemVersion.majorVersion != 16) return;
        dispatch_async(dispatch_get_main_queue(), ^{
            KFNGridTrace(@"build", @"grid10-release-state");
            KFNGridReload();
            CFNotificationCenterAddObserver(CFNotificationCenterGetDarwinNotifyCenter(), NULL,
                KFNGridDidChange, CFSTR("com.roboa.ios26spoofer/preferences.changed"),
                NULL, CFNotificationSuspensionBehaviorDeliverImmediately);
            KFNInstallGridHooks(80);
        });
    }
}
