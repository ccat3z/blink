//////////////////////////////////////////////////////////////////////////////////
//
// B L I N K
//
// Copyright (C) 2016-2019 Blink Mobile Shell Project
//
// This file is part of Blink.
//
// Blink is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// Blink is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE.  See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with Blink. If not, see <http://www.github.com/blinksh/blink>.
//
// In addition, Blink is also subject to certain additional terms under
// GNU GPL version 3 section 7.
//
// You should have received a copy of these additional terms immediately
// following the terms and conditions of the GNU General Public License
// which accompanied the Blink Source Code. If not, see
// <http://www.github.com/blinksh/blink>.
//
////////////////////////////////////////////////////////////////////////////////

#import "LayoutConstraintManager.h"
#import "DeviceInfo.h"
#import <Blink-Swift.h>

@interface LayoutConstraintManager ()

@property (nonatomic, weak) UIView *managedView;
@property (nonatomic, weak) UIKeyboardLayoutGuide *keyboardGuide;
@property (nonatomic, assign) BKLayoutMode currentLayoutMode;
@property (nonatomic, assign) BOOL isLayoutLocked;
@property (nonatomic, assign) CGRect lockedFrame;
// Superview size the Duo Fill insets were computed for; zero when none.
@property (nonatomic, assign) CGSize duoFillSize;
@property (nonatomic, assign) NSUInteger duoFillSettleTries;

// Constraint properties
@property (nonatomic, strong) NSLayoutConstraint *topConstraint;
@property (nonatomic, strong) NSLayoutConstraint *leadingConstraint;
@property (nonatomic, strong) NSLayoutConstraint *trailingConstraint;
@property (nonatomic, strong) NSLayoutConstraint *bottomConstraint;
@property (nonatomic, strong) NSLayoutConstraint *bottomFallbackConstraint;
@property (nonatomic, strong) NSLayoutConstraint *bottomToKeyboardConstraint;
@property (nonatomic, strong) NSLayoutConstraint *minHeightConstraint;
@property (nonatomic, strong) NSLayoutConstraint *widthConstraint;
@property (nonatomic, strong) NSLayoutConstraint *heightConstraint;
@property (nonatomic, assign) BOOL keyboardGuidesInstalled;

- (UIEdgeInsets)additionalCornerInsetsFromRootView:(UIView *)rootView inView:(UIView *)view;


@end

@implementation LayoutConstraintManager

+ (instancetype)managerForView:(UIView *)view 
                    layoutMode:(BKLayoutMode)mode 
                keyboardGuide:(UIKeyboardLayoutGuide *)keyboardGuide {
    LayoutConstraintManager *manager = [[LayoutConstraintManager alloc] init];
    manager.managedView = view;
    manager.keyboardGuide = keyboardGuide;
    manager.currentLayoutMode = mode;
    manager.isLayoutLocked = NO;
    
    [manager setupLayoutConstraints];
    [manager updateConstraintsForCurrentState];

    return manager;
}

- (void)setupLayoutConstraints {
    if (!self.managedView) return;

    UIView *view = self.managedView;
    UIView *superview = view.superview;
    if (!superview) return;

    view.translatesAutoresizingMaskIntoConstraints = NO;

    self.topConstraint = [view.topAnchor constraintEqualToAnchor:superview.topAnchor];
    self.leadingConstraint = [view.leadingAnchor constraintEqualToAnchor:superview.leadingAnchor];
    self.trailingConstraint = [view.trailingAnchor constraintEqualToAnchor:superview.trailingAnchor];

    self.bottomConstraint =
      [view.bottomAnchor constraintLessThanOrEqualToAnchor:superview.bottomAnchor constant:0];
    self.bottomConstraint.priority = UILayoutPriorityRequired;

    // Holds the bottom until the keyboard guide takes over.
    self.bottomFallbackConstraint =
      [view.bottomAnchor constraintEqualToAnchor:superview.bottomAnchor];
    self.bottomFallbackConstraint.priority = UILayoutPriorityDefaultHigh;

    // Absolute size, active only while locked.
    self.widthConstraint = [view.widthAnchor constraintEqualToConstant:0];
    self.heightConstraint = [view.heightAnchor constraintEqualToConstant:0];
    self.widthConstraint.priority = UILayoutPriorityRequired;
    self.heightConstraint.priority = UILayoutPriorityRequired;

    [NSLayoutConstraint activateConstraints:@[
        self.topConstraint,
        self.leadingConstraint,
        self.trailingConstraint,
        self.bottomConstraint,
        self.bottomFallbackConstraint,
    ]];

    [self setupKeyboardGuides];
}

- (BOOL)isSceneForegroundActive {
    UIWindowScene *scene = self.managedView.window.windowScene;
    return scene != nil && scene.activationState == UISceneActivationStateForegroundActive;
}

// Must be foreground-active for the keyboard guide to latch. Idempotent.
- (void)setupKeyboardGuides {
    if (self.keyboardGuidesInstalled) return;
    if (!self.keyboardGuide) return;
    if (![self isSceneForegroundActive]) return;

    UIView *view = self.managedView;

    self.bottomToKeyboardConstraint =
      [view.bottomAnchor constraintEqualToAnchor:self.keyboardGuide.topAnchor];
    self.bottomToKeyboardConstraint.priority = UILayoutPriorityDefaultHigh;

    // Prevents the view from collapsing when the keyboard takes most of the height.
    self.minHeightConstraint =
      [view.heightAnchor constraintGreaterThanOrEqualToConstant:50];
    self.minHeightConstraint.priority = UILayoutPriorityRequired;

    self.keyboardGuidesInstalled = YES;

    if (!self.isLayoutLocked) {
        [self activateKeyboardPin];
    }
}

- (void)activateKeyboardPin {
    self.bottomFallbackConstraint.active = NO;
    self.bottomToKeyboardConstraint.active = YES;
    self.minHeightConstraint.active = YES;
}

- (void)updateLayoutMode:(BKLayoutMode)mode {
    if (self.isLayoutLocked) return;

    self.currentLayoutMode = mode;
    self.duoFillSize = CGSizeZero;
    [self updateConstraintsForCurrentState];
}

- (void)setLayoutLocked:(BOOL)locked withFrame:(CGRect)frame {
    self.isLayoutLocked = locked;
    self.lockedFrame = frame;

    if (locked) {
        [self applyLockedFrameConstraints:frame];
    } else {
        [self releaseLockedFrameConstraints];
        [self updateConstraintsForCurrentState];
    }
}

- (BOOL)isDuoFill {
    return DeviceInfo.shared.isDuo
        && [LayoutConstraintManager resolve:self.currentLayoutMode] == BKLayoutModeFill;
}

- (void)updateConstraintsForCurrentState {
    if (self.isLayoutLocked) return;

    CGSize size = self.managedView.superview.bounds.size;
    if ([self isDuoFill]) {
        // Fill on Duo is settled once per geometry. Whatever moves the system
        // chrome without resizing the window (a Live Activity growing the
        // Dynamic Island, the safe area following it) is ignored: the terminal
        // does not give the island room, so it must not react to it either.
        if (!CGSizeEqualToSize(self.duoFillSize, CGSizeZero) && CGSizeEqualToSize(self.duoFillSize, size)) return;
        self.duoFillSettleTries = 0;
    }

    [self _applyInsetsForCurrentState];
    [self _settleDuoFillSize:size];
}

- (void)_applyInsetsForCurrentState {
    UIEdgeInsets insets = [self calculateInsetsForLayoutMode:self.currentLayoutMode];

    if (!UIEdgeInsetsEqualToEdgeInsets(self.currentInsets, insets)) {
        self.topConstraint.constant = insets.top;
        self.leadingConstraint.constant = insets.left;
        self.trailingConstraint.constant = -insets.right;
        self.bottomConstraint.constant = -insets.bottom;
        self.bottomFallbackConstraint.constant = -insets.bottom;
    }
}

// The reserved regions and the root margins arrive after the first layout,
// so keep re-evaluating for a short while. After that Fill stays put until
// the geometry or the mode changes.
- (void)_settleDuoFillSize:(CGSize)size {
    static const NSUInteger kMaxSettleTries = 10;
    if (![self isDuoFill]) {
        self.duoFillSize = CGSizeZero;
        return;
    }
    self.duoFillSize = size;
    if (self.duoFillSettleTries >= kMaxSettleTries) return;
    self.duoFillSettleTries++;

    __weak typeof(self) weakSelf = self;
    dispatch_after(dispatch_time(DISPATCH_TIME_NOW, (int64_t)(0.3 * NSEC_PER_SEC)), dispatch_get_main_queue(), ^{
        typeof(self) self = weakSelf;
        if (!self || !self.managedView.superview) return;
        CGSize size = self.managedView.superview.bounds.size;
        if (!CGSizeEqualToSize(self.duoFillSize, size)) return;
        [self _applyInsetsForCurrentState];
        [self _settleDuoFillSize:size];
    });
}

// Freeze the view to an absolute frame, with no kbd pull.
- (void)applyLockedFrameConstraints:(CGRect)frame {
    self.trailingConstraint.active = NO;
    self.bottomConstraint.active = NO;
    self.bottomFallbackConstraint.active = NO;
    self.bottomToKeyboardConstraint.active = NO;
    self.minHeightConstraint.active = NO;

    self.topConstraint.constant = frame.origin.y;
    self.leadingConstraint.constant = frame.origin.x;
    self.widthConstraint.constant = frame.size.width;
    self.heightConstraint.constant = frame.size.height;

    self.widthConstraint.active = YES;
    self.heightConstraint.active = YES;
}

- (void)releaseLockedFrameConstraints {
    self.widthConstraint.active = NO;
    self.heightConstraint.active = NO;

    self.trailingConstraint.active = YES;
    self.bottomConstraint.active = YES;

    if (self.keyboardGuidesInstalled) {
        [self activateKeyboardPin];
    } else {
        self.bottomFallbackConstraint.active = YES;
    }
}

- (UIEdgeInsets)additionalCornerInsetsFromRootView:(UIView *)rootView inView:(UIView *)view {
    if (@available(iOS 27.1, *)) {
        UIEdgeInsets base = [rootView edgeInsetsForLayoutRegion:
            [UIViewLayoutRegion safeAreaLayoutRegionWithCornerAdaptation:UIViewLayoutRegionAdaptivityAxisNone]];
        UIEdgeInsets horizontal = [rootView edgeInsetsForLayoutRegion:
            [UIViewLayoutRegion safeAreaLayoutRegionWithCornerAdaptation:UIViewLayoutRegionAdaptivityAxisHorizontal]];
        UIEdgeInsets vertical = [rootView edgeInsetsForLayoutRegion:
            [UIViewLayoutRegion safeAreaLayoutRegionWithCornerAdaptation:UIViewLayoutRegionAdaptivityAxisVertical]];
        CGRect baseFrame = [rootView convertRect:UIEdgeInsetsInsetRect(rootView.bounds, base) toView:view];
        CGRect horizontalFrame = [rootView convertRect:UIEdgeInsetsInsetRect(rootView.bounds, horizontal) toView:view];
        CGRect verticalFrame = [rootView convertRect:UIEdgeInsetsInsetRect(rootView.bounds, vertical) toView:view];
        // Compare matched regions in the constraint parent's coordinates. Only
        // add the extra corner clearance, not the full camera/status-bar inset.
        return UIEdgeInsetsMake(
            MAX(0, CGRectGetMinY(verticalFrame) - CGRectGetMinY(baseFrame)),
            MAX(0, CGRectGetMinX(horizontalFrame) - CGRectGetMinX(baseFrame)),
            MAX(0, CGRectGetMaxY(baseFrame) - CGRectGetMaxY(verticalFrame)),
            MAX(0, CGRectGetMaxX(baseFrame) - CGRectGetMaxX(horizontalFrame))
        );
    }
    return UIEdgeInsetsZero;
}

// Fill geometry on the Duo, a pure function of the terminal view's bounds.
//
// The terminal ignores the Dynamic Island and the camera: a safe-area margin
// that exists only because an occlusion region sits in it is dropped, so
// Fill is the minimum margin there, folded or not, and a Live Activity
// growing the island changes nothing. The other margins (home indicator,
// fold) keep upstream's rule: a third of the safe inset, minimum 8 pt, plus
// the corner padding. `regions` are the occlusion regions as CGRect values
// in `bounds`.
+ (UIEdgeInsets)duoFillInsetsInBounds:(CGRect)bounds
                          safeArea:(UIEdgeInsets)safeArea
                           margins:(UIEdgeInsets)margins
                           corners:(UIEdgeInsets)corners
                           regions:(NSArray<NSValue *> *)regions {
    static const CGFloat kFillMinMargin = 8.0;
    UIEdgeInsets fillSafe = safeArea;
    CGRect safe = UIEdgeInsetsInsetRect(bounds, safeArea);
    for (NSValue *value in regions) {
        CGRect frame = value.CGRectValue;
        // The margins the region lies entirely inside of are the island's.
        if (safeArea.left > 0 && CGRectGetMaxX(frame) <= CGRectGetMinX(safe)) fillSafe.left = 0;
        if (safeArea.right > 0 && CGRectGetMinX(frame) >= CGRectGetMaxX(safe)) fillSafe.right = 0;
        if (safeArea.top > 0 && CGRectGetMaxY(frame) <= CGRectGetMinY(safe)) fillSafe.top = 0;
        if (safeArea.bottom > 0 && CGRectGetMinY(frame) >= CGRectGetMaxY(safe)) fillSafe.bottom = 0;
    }
    UIEdgeInsets fillMargins = margins;
    if (fillSafe.left == 0) fillMargins.left = 0;
    if (fillSafe.right == 0) fillMargins.right = 0;
    if (fillSafe.top == 0) fillMargins.top = 0;
    if (fillSafe.bottom == 0) fillMargins.bottom = 0;

    return UIEdgeInsetsMake(
        MAX(kFillMinMargin, MAX(corners.top, MIN(fillSafe.top, fillMargins.top / 3.0))),
        MAX(kFillMinMargin, MAX(corners.left, MIN(fillSafe.left, fillMargins.left / 3.0))),
        MAX(kFillMinMargin, MAX(corners.bottom, MIN(fillSafe.bottom, fillMargins.bottom / 3.0))),
        MAX(kFillMinMargin, MAX(corners.right, MIN(fillSafe.right, fillMargins.right / 3.0)))
    );
}

- (NSArray<NSValue *> *)occlusionRegionsInView:(UIView *)view {
    NSMutableArray<NSValue *> *regions = [NSMutableArray array];
    if (@available(iOS 27.1, *)) {
        for (UIViewReservedRegion *region in [view reservedRegionsOfKind:UIViewReservedRegionKind.occlusionRegionKind]) {
            [regions addObject:[NSValue valueWithCGRect:region.frame]];
        }
    }
    return regions;
}

- (UIEdgeInsets)calculateInsetsForLayoutMode:(BKLayoutMode)mode {
    UIView *view = self.managedView;
    UIWindow *window = view.window;
    if (!window) return UIEdgeInsetsZero;

    // Flush pending layout so safeAreaInsets reflect the current state, not
    // a transient value from a window move or status-bar appearance change.
    [window layoutIfNeeded];

    if (window == ShadowWindow.shared || window.windowScene.session.role == UIWindowSceneSessionRoleExternalDisplayNonInteractive) {
        return ShadowWindow.shared.refWindow.safeAreaInsets;
    }

    BOOL isExternal = (UIScreen.mainScreen != window.screen);

    UIEdgeInsets deviceMargins = window.safeAreaInsets;
    UIEdgeInsets result = UIEdgeInsetsZero;

    mode = [LayoutConstraintManager resolve:mode];

    switch (mode) {
        case BKLayoutModeCover:
            break;

        case BKLayoutModeSafeFit: {
            result = deviceMargins;
            // We use the statusBar calculation instead of safe area because the goal of Fit
            // is to be visible at all times, and the safeArea also has not been reliable sometimes.
            UIStatusBarManager *sbm = window.windowScene.statusBarManager;
            if (sbm) {
                result.top = MAX(result.top, sbm.statusBarFrame.size.height);
            }
            break;
        }

        case BKLayoutModeFill: {
            static const CGFloat kFillMinMargin = 8.0;
            if (DeviceInfo.shared.isDuo) {
                // Keep corner avoidance independent of Duo's asymmetric chrome:
                // a zero safe inset must not erase the corner-padding minimum.
                UIView *rootView = window.rootViewController.viewIfLoaded;
                UIEdgeInsets margins = rootView ? rootView.layoutMargins : deviceMargins;
                UIEdgeInsets safeFit = deviceMargins;
                UIStatusBarManager *sbm = window.windowScene.statusBarManager;
                if (sbm) safeFit.top = MAX(safeFit.top, sbm.statusBarFrame.size.height);
                UIEdgeInsets corners = UIEdgeInsetsZero;
                if (rootView && view.superview) {
                    corners = [self additionalCornerInsetsFromRootView:rootView inView:view.superview];
                }
                result = [LayoutConstraintManager duoFillInsetsInBounds:view.superview.bounds
                                                              safeArea:safeFit
                                                               margins:margins
                                                               corners:corners
                                                               regions:[self occlusionRegionsInView:view.superview]];
                break;
            }
            if (isExternal) {
                result = deviceMargins;
                break;
            }
            if (!DeviceInfo.shared.hasCorners) {
                break;
            }
            // Floor so Fill stays within the view and consistent, also when safeArea may misreport 0.
            CGFloat m = MAX(deviceMargins.top / 3.0, kFillMinMargin);
            result.top = m;
            result.left = m;
            result.right = MAX(deviceMargins.right, m);
            result.bottom = m;
            break;
        }

        case BKLayoutModeDefault:
            NSAssert(NO, @"BKLayoutModeDefault should not reach geometry; +resolve: must convert it to a concrete mode.");
            break;
    }

    return result;
}

- (UIEdgeInsets)currentInsets {
    return UIEdgeInsetsMake(
        self.topConstraint.constant,
        self.leadingConstraint.constant,
        -self.bottomConstraint.constant,
        -self.trailingConstraint.constant
    );
}

+ (BKLayoutMode) deviceDefaultLayoutMode {
  return [self supportsLayoutMode:BKLayoutModeFill]
    ? BKLayoutModeFill
    : BKLayoutModeSafeFit;
}

+ (BKLayoutMode)resolve:(BKLayoutMode)mode {
  if (mode == BKLayoutModeDefault) {
    return [self deviceDefaultLayoutMode];
  }
  if (![self supportsLayoutMode:mode]) {
    return BKLayoutModeCover;
  }
  return mode;
}

+ (BOOL)supportsLayoutMode:(BKLayoutMode)mode {
  if (mode == BKLayoutModeFill) {
    return UIDevice.currentDevice.userInterfaceIdiom == UIUserInterfaceIdiomPad
      || DeviceInfo.shared.isDuo;
  }
  return YES;
}

@end
