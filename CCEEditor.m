#import "CCEEditor.h"
#import "CCEGallery.h"
#import "CCEStore.h"
#import <objc/runtime.h>

static __weak CCEEditor *gActive;

#pragma mark - Tile chrome

// Remove badge and resize handle drawn over one module.
@interface CCETileChrome : UIView
@property (nonatomic, copy) NSString *identifier;
@property (nonatomic, strong) UIButton *badge;
@property (nonatomic, strong) UIView *handle;
@end

@implementation CCETileChrome {
	CAShapeLayer *_arc;
}

- (instancetype)initWithFrame:(CGRect)frame {
	if (!(self = [super initWithFrame:frame])) return nil;
	_handle = [UIView new];
	_handle.isAccessibilityElement = YES;
	_handle.accessibilityLabel = @"Resize";
	_arc = [CAShapeLayer layer];
	_arc.fillColor = nil;
	_arc.strokeColor = UIColor.whiteColor.CGColor;
	_arc.lineWidth = 5;
	_arc.lineCap = kCALineCapRound;
	_arc.shadowOpacity = 0.25;
	_arc.shadowRadius = 2;
	_arc.shadowOffset = CGSizeZero;
	[_handle.layer addSublayer:_arc];
	[self addSubview:_handle];

	_badge = [UIButton buttonWithType:UIButtonTypeCustom];
	UIVisualEffectView *blur = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialLight]];
	blur.frame = CGRectMake(10, 10, 24, 24);
	blur.layer.cornerRadius = 12;
	blur.clipsToBounds = YES;
	blur.userInteractionEnabled = NO;
	UIImageView *minus = [[UIImageView alloc] initWithImage:[UIImage systemImageNamed:@"minus" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:12 weight:UIImageSymbolWeightBold]]];
	minus.tintColor = UIColor.blackColor;
	minus.center = CGPointMake(12, 12);
	[blur.contentView addSubview:minus];
	[_badge addSubview:blur];
	_badge.accessibilityLabel = @"Remove";
	[self addSubview:_badge];
	return self;
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGSize size = self.bounds.size;
	BOOL rtl = self.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
	_badge.frame = CGRectMake(rtl ? size.width - 29 : -15, -15, 44, 44);
	_handle.bounds = CGRectMake(0, 0, 44, 44);
	_handle.center = CGPointMake(rtl ? 14 : size.width - 14, size.height - 14);

	// A quarter circle hugging the tile's corner, like iOS 18.
	UIBezierPath *path = [UIBezierPath bezierPathWithArcCenter:CGPointMake(rtl ? 27 : 17, 17) radius:17 startAngle:rtl ? M_PI * 0.56 : M_PI * 0.06 endAngle:rtl ? M_PI * 0.94 : M_PI * 0.44 clockwise:YES];
	_arc.path = path.CGPath;
}

- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event { return CGRectContainsPoint(CGRectInset(self.bounds, -15, -15), point); }

- (UIView *)hitTest:(CGPoint)point withEvent:(UIEvent *)event {
	// The badge and handle first, including the parts that stick out; then the tile itself.
	for (UIView *view in @[_badge, _handle]) {
		if (!view.hidden && self.alpha > 0.01 && CGRectContainsPoint(view.frame, point)) return view;
	}
	return CGRectContainsPoint(self.bounds, point) ? self : nil;
}
@end

// Covers the grid while editing, so touches never reach the modules.
@interface CCECanvas : UIView
@end
@implementation CCECanvas
- (BOOL)pointInside:(CGPoint)point withEvent:(UIEvent *)event { return CGRectContainsPoint(CGRectInset(self.bounds, -30, -30), point); }
@end

#pragma mark - Editor

@interface CCEEditor () <UIGestureRecognizerDelegate>
@end

@implementation CCEEditor {
	__weak CCUIModularControlCenterOverlayViewController *_overlay;
	BOOL _expanded, _removing;

	UIVisualEffectView *_pencil, *_addPill, *_donePill;
	CCECanvas *_canvas;
	CCEGallery *_gallery;
	NSMutableDictionary<NSString *, CCETileChrome *> *_chromes;
	CGFloat _addedInset;
	NSString *_justAdded;

	// Current drag or resize
	NSString *_dragID;
	__weak UIView *_dragView;
	CGRect _dragFrame;
	CGPoint _grabOffset;
	CGRect _startFrame;
	CGPoint _startPoint;
	CCERect _startRect, _targetRect;
	CCEItemMap *_base;
	BOOL _resizing;
	CADisplayLink *_autoscroll;
	__weak UIGestureRecognizer *_dragGesture;
	UISelectionFeedbackGenerator *_tick;
}

+ (CCEEditor *)active { return gActive; }

+ (CCEEditor *)editorForOverlay:(CCUIModularControlCenterOverlayViewController *)overlay create:(BOOL)create {
	static const void *key = &key;
	CCEEditor *editor = objc_getAssociatedObject(overlay, key);
	if (!editor && create) {
		editor = [[self alloc] initWithOverlay:overlay];
		objc_setAssociatedObject(overlay, key, editor, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	}
	return editor;
}

- (instancetype)initWithOverlay:(CCUIModularControlCenterOverlayViewController *)overlay {
	if (!(self = [super init])) return nil;
	_overlay = overlay;
	_chromes = [NSMutableDictionary new];

	_pencil = [self pillWithSymbol:@"pencil" title:nil action:@selector(beginEditing)];
	_pencil.contentView.subviews.firstObject.accessibilityLabel = @"Edit Controls";
	_addPill = [self pillWithSymbol:@"plus" title:@"Add a Control" action:@selector(showGallery)];
	_donePill = [self pillWithSymbol:nil title:@"Done" action:@selector(endEditing)];
	for (UIView *pill in @[_pencil, _addPill, _donePill]) {
		pill.alpha = 0;
		[overlay.view addSubview:pill];
	}

	UILongPressGestureRecognizer *press = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(backgroundPressed:)];
	press.delegate = self;
	[overlay.overlayScrollView addGestureRecognizer:press];
	return self;
}

- (UIVisualEffectView *)pillWithSymbol:(NSString *)symbol title:(NSString *)title action:(SEL)action {
	UIVisualEffectView *pill = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemThinMaterialDark]];
	UIButton *button = [UIButton buttonWithType:UIButtonTypeSystem];
	button.tintColor = UIColor.whiteColor;
	button.titleLabel.font = [UIFont systemFontOfSize:16 weight:UIFontWeightSemibold];
	if (title) [button setTitle:symbol ? [@" " stringByAppendingString:title] : title forState:UIControlStateNormal];
	if (symbol) [button setImage:[UIImage systemImageNamed:symbol withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:title ? 15 : 18 weight:UIImageSymbolWeightSemibold]] forState:UIControlStateNormal];
	[button addTarget:self action:action forControlEvents:UIControlEventTouchUpInside];
	CGFloat width = title ? ceil([button sizeThatFits:CGSizeZero].width) + 36 : 44;
	pill.bounds = CGRectMake(0, 0, width, 44);
	pill.clipsToBounds = YES;
	pill.layer.cornerRadius = 22;
	pill.layer.cornerCurve = kCACornerCurveContinuous;
	button.frame = pill.bounds;
	[pill.contentView addSubview:button];
	return pill;
}

#pragma mark Shortcuts

- (CCUIModuleCollectionView *)grid { return _overlay.overlayModuleCollectionView; }

- (CCUIModuleCollectionViewController *)controller {
	id source = self.grid.layoutSource;
	return [source respondsToSelector:@selector(_refreshPositionProviders)] ? source : nil;
}

- (BOOL)ownsCollection:(CCUIModuleCollectionViewController *)controller { return controller && controller == self.controller; }

- (int)columns { return (int)self.controller._activePositionProvider.maximumLayoutSize.width; }

// Landscape on iPhone packs by height; Control Center keeps doing that itself.
- (BOOL)canEdit {
	int columns = self.columns;
	if (columns < 2 || columns > 32) return NO;
	return ![[NSClassFromString(@"SBLockScreenManager") sharedInstance] isUILocked];
}

- (NSArray<CCUIContentModuleContainerView *> *)containers {
	NSMutableArray *result = [NSMutableArray new];
	Class cls = NSClassFromString(@"CCUIContentModuleContainerView");
	for (CCUIContentModuleContainerView *view in self.grid.subviews) {
		if ([view isKindOfClass:cls] && view.moduleIdentifier && ![CCEStore isTransient:view.moduleIdentifier]) [result addObject:view];
	}
	return result;
}

- (UIView *)containerFor:(NSString *)identifier {
	for (CCUIContentModuleContainerView *view in self.containers) if ([view.moduleIdentifier isEqualToString:identifier]) return view;
	return nil;
}

// What is on screen right now, without the rows taken by call indicators.
- (CCEItemMap *)currentItems {
	NSMutableDictionary *items = [NSMutableDictionary new];
	CCUIControlCenterPositionProvider *provider = self.controller._activePositionProvider;
	for (CCUIContentModuleContainerView *view in self.containers) {
		CCUILayoutRect r = [provider layoutRectForIdentifier:view.moduleIdentifier];
		if (!r.size.width || !r.size.height) continue;
		items[view.moduleIdentifier] = CCEBox((CCERect){(int)r.origin.x, (int)r.origin.y - self.rowOffset, (int)r.size.width, (int)r.size.height});
	}
	return CCEResolve(items, nil, NULL, self.columns, YES);
}

- (int)rowOffset { return CCEStore.shared.hasCustomLayout ? CCEStore.shared.rowOffset : 0; }

#pragma mark Visibility

- (void)presentationStateChanged {
	if (_overlay.presentationState != 2) [self endEditing];
	if (_overlay.presentationState == 0) _expanded = NO;
	[self updatePills];
}

- (void)setModuleExpanded:(BOOL)expanded {
	_expanded = expanded;
	[self updatePills];
}

- (void)updatePills {
	BOOL visible = _overlay.presentationState == 2 && !_expanded && (_editing || self.canEdit);
	[self layoutPills];
	for (UIView *pill in @[_pencil, _addPill, _donePill]) {
		BOOL show = visible && (pill != _pencil) == _editing;
		if (show == (pill.alpha > 0.5)) continue;
		if (show) { [_overlay.view bringSubviewToFront:pill]; pill.transform = CGAffineTransformMakeScale(0.8, 0.8); }
		[UIView animateWithDuration:0.3 delay:0 usingSpringWithDamping:0.8 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:^{
			pill.alpha = show;
			pill.transform = show ? CGAffineTransformIdentity : CGAffineTransformMakeScale(0.8, 0.8);
		} completion:nil];
	}
	if (_gallery) [_overlay.view bringSubviewToFront:_gallery];
}

- (void)layoutPills {
	UIView *view = _overlay.view;
	CGSize size = view.bounds.size;
	UIEdgeInsets safe = view.safeAreaInsets;
	CGFloat y = size.height - MAX(safe.bottom, 12) - 30;
	// Home button iPhones put the grid at the bottom of the screen: use the space above it instead.
	CGRect grid = [self.grid convertRect:self.grid.bounds toView:view];
	BOOL bottomIsTaken = CGRectGetMaxY(grid) > y - 22;
	if (bottomIsTaken && CGRectGetMinY(grid) - safe.top > 110) y = CGRectGetMinY(grid) - 36;
	CGFloat middle = size.width / 2, total = _addPill.bounds.size.width + 12 + _donePill.bounds.size.width;
	_pencil.center = CGPointMake(middle, y);
	_addPill.center = CGPointMake(middle - total / 2 + _addPill.bounds.size.width / 2, y);
	_donePill.center = CGPointMake(middle + total / 2 - _donePill.bounds.size.width / 2, y);
}

- (void)overlayDidLayout {
	if (_editing && !self.canEdit) { [self endEditing]; return; } // rotated to landscape
	[self updatePills];
	if (_editing) [self layoutCanvas];
}

- (BOOL)blocksGesture:(UIGestureRecognizer *)gesture {
	if (!_editing) return NO;
	static NSArray<NSString *> *names;
	if (!names) names = @[@"_collectionViewDismissalFlickGesture", @"_collectionViewDismissalPanGesture", @"_collectionViewDismissalTapGesture", @"_headerPocketViewDismissalPanGesture", @"_headerPocketViewDismissalTapGesture"];
	for (NSString *name in names) {
		Ivar ivar = class_getInstanceVariable(object_getClass(_overlay), name.UTF8String);
		if (ivar && object_getIvar(_overlay, ivar) == gesture) return YES;
	}
	return NO;
}

#pragma mark Session

- (void)backgroundPressed:(UILongPressGestureRecognizer *)press {
	if (press.state == UIGestureRecognizerStateBegan) [self beginEditing];
}

- (void)beginEditing {
	if (_editing || _expanded || _overlay.presentationState != 2 || !self.canEdit || !self.controller) return;
	_editing = YES;
	gActive = self;
	[[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
	_tick = [UISelectionFeedbackGenerator new];

	_canvas = [CCECanvas new];
	UILongPressGestureRecognizer *drag = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(dragged:)];
	drag.minimumPressDuration = 0.12;
	drag.delegate = self;
	[_canvas addGestureRecognizer:drag];
	[_canvas addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(canvasTapped:)]];
	[self.grid.superview insertSubview:_canvas aboveSubview:self.grid];

	UIScrollView *scroll = _overlay.overlayScrollView; // room to scroll the last row clear of the buttons
	_addedInset = 70;
	UIEdgeInsets inset = scroll.contentInset;
	inset.bottom += _addedInset;
	scroll.contentInset = inset;

	[self rebuildChromes];
	[self updatePills];
}

- (void)endEditing {
	if (!_editing) return;
	if (_dragID) [self finishDrag:NO];
	_editing = NO;
	if (gActive == self) gActive = nil;
	[_gallery dismiss];

	UIScrollView *scroll = _overlay.overlayScrollView;
	UIEdgeInsets inset = scroll.contentInset;
	inset.bottom = MAX(0, inset.bottom - _addedInset);
	for (UIView *view in self.containers) [view.layer removeAnimationForKey:@"CCEJiggle"];

	UIView *canvas = _canvas;
	_canvas = nil;
	[_chromes removeAllObjects];
	canvas.userInteractionEnabled = NO;
	[UIView animateWithDuration:0.25 animations:^{
		canvas.alpha = 0;
		scroll.contentInset = inset;
	} completion:^(BOOL finished) { [canvas removeFromSuperview]; }];
	[self updatePills];
}

- (void)canvasTapped:(UITapGestureRecognizer *)tap {
	if ([tap.view hitTest:[tap locationInView:tap.view] withEvent:nil] == tap.view) [self endEditing];
}

- (void)rebuildChromes {
	NSMutableSet *gone = [NSMutableSet setWithArray:_chromes.allKeys];
	for (CCUIContentModuleContainerView *container in self.containers) {
		NSString *identifier = container.moduleIdentifier;
		[gone removeObject:identifier];
		CCETileChrome *chrome = _chromes[identifier];
		if (!chrome) {
			chrome = [CCETileChrome new];
			chrome.identifier = identifier;
			[chrome.badge addTarget:self action:@selector(removeTapped:) forControlEvents:UIControlEventTouchUpInside];
			UILongPressGestureRecognizer *resize = [[UILongPressGestureRecognizer alloc] initWithTarget:self action:@selector(resized:)];
			resize.minimumPressDuration = 0;
			[chrome.handle addGestureRecognizer:resize];
			[_canvas addSubview:chrome];
			_chromes[identifier] = chrome;
			chrome.alpha = 0;
			[UIView animateWithDuration:0.25 animations:^{ chrome.alpha = 1; }];
		}
		CCUILayoutSize natural = [CCEStore.shared naturalSizeForIdentifier:identifier];
		int w[CCE_MAX_SIZES], h[CCE_MAX_SIZES];
		chrome.handle.hidden = cce_allowed_sizes((int)natural.width, (int)natural.height, self.columns, w, h) < 2;
		[self jiggle:container with:chrome];
	}
	for (NSString *identifier in gone) {
		[_chromes[identifier] removeFromSuperview];
		_chromes[identifier] = nil;
	}
	[self layoutCanvas];
}

- (void)layoutCanvas {
	_canvas.bounds = self.grid.bounds;
	_canvas.center = self.grid.center;
	for (CCUIContentModuleContainerView *container in self.containers) {
		CCETileChrome *chrome = _chromes[container.moduleIdentifier];
		CGRect frame = [self.grid frameForSubview:container];
		chrome.bounds = CGRectMake(0, 0, frame.size.width, frame.size.height);
		chrome.center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
		[chrome layoutIfNeeded];
	}
}

// The same additive animation on the module and its chrome keeps the two in step.
- (void)jiggle:(UIView *)container with:(UIView *)chrome {
	if (UIAccessibilityIsReduceMotionEnabled()) return;
	if ([container.layer animationForKey:@"CCEJiggle"] && [chrome.layer animationForKey:@"CCEJiggle"]) return;
	CGFloat longest = MAX(MAX(container.bounds.size.width, container.bounds.size.height), 60);
	CGFloat angle = 0.9 / longest; // about the same travel at the edge for every tile size
	CAKeyframeAnimation *wave = [CAKeyframeAnimation animationWithKeyPath:@"transform.rotation.z"];
	wave.values = @[@(-angle), @(angle), @(-angle)];
	wave.timingFunctions = @[[CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut], [CAMediaTimingFunction functionWithName:kCAMediaTimingFunctionEaseInEaseOut]];
	wave.duration = 0.26 + arc4random_uniform(40) / 1000.0;
	wave.beginTime = CACurrentMediaTime() - arc4random_uniform(300) / 1000.0;
	wave.repeatCount = HUGE_VALF;
	wave.additive = YES;
	for (UIView *view in @[container, chrome]) [view.layer addAnimation:wave forKey:@"CCEJiggle"];
}

- (void)relayoutAnimated:(BOOL)animated {
	[self.controller _refreshPositionProviders];
	void (^layout)(void) = ^{
		[self.grid setNeedsLayout];
		[self->_overlay.view setNeedsLayout];
		[self->_overlay.view layoutIfNeeded];
		[self.grid layoutIfNeeded];
		[self layoutCanvas];
	};
	if (!animated) { layout(); return; }
	[UIView animateWithDuration:0.4 delay:0 usingSpringWithDamping:0.82 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction | UIViewAnimationOptionBeginFromCurrentState animations:layout completion:nil];
}

- (void)modulesDidChange {
	if (!_editing) return;
	_removing = NO;
	if (_dragID) [self finishDrag:NO];
	[self relayoutAnimated:YES];
	[self rebuildChromes];
	NSString *added = _justAdded;
	UIView *view = added ? [self containerFor:added] : nil;
	if (!view) return;
	_justAdded = nil;
	view.transform = CGAffineTransformMakeScale(0.4, 0.4);
	view.alpha = 0;
	[UIView animateWithDuration:0.45 delay:0.1 usingSpringWithDamping:0.7 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
		view.transform = CGAffineTransformIdentity;
		view.alpha = 1;
	} completion:nil];
	UIScrollView *scroll = _overlay.overlayScrollView;
	[scroll scrollRectToVisible:CGRectInset([self.grid convertRect:[self.grid frameForSubview:view] toView:scroll], 0, -20) animated:YES];
	if (CCEStore.shared.hasCustomLayout) [CCEStore.shared saveItems:self.currentItems];
}

// For changes the settings provider doesn't announce. Goes the same way an edit in Settings would.
- (void)reloadModules {
	CCUIModuleCollectionViewController *controller = self.controller;
	id manager = [controller valueForKey:@"_settingsManager"];
	[controller orderedEnabledModuleIdentifiersChangedForSettingsManager:manager];
}

- (void)removeTapped:(UIButton *)badge {
	CCETileChrome *chrome = (CCETileChrome *)badge.superview;
	NSString *identifier = chrome.identifier;
	UIView *container = [self containerFor:identifier];
	if (_dragID || _removing || !container) return;
	_removing = YES;
	[[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleLight] impactOccurred];
	// Pin everything else first, so removing one control leaves the rest where they are.
	NSMutableDictionary *items = [self.currentItems mutableCopy];
	[UIView animateWithDuration:0.22 delay:0 options:UIViewAnimationOptionCurveEaseIn animations:^{
		container.transform = chrome.transform = CGAffineTransformMakeScale(0.3, 0.3);
		container.alpha = chrome.alpha = 0;
	} completion:^(BOOL finished) {
		[items removeObjectForKey:identifier];
		[CCEStore.shared saveItems:CCEResolve(items, nil, NULL, self.columns, YES)];
		[CCEStore.shared removeModule:identifier];
		[self reloadModules];
		// Loading is asynchronous; never leave the badges disabled or a tile invisible.
		dispatch_after(dispatch_time(DISPATCH_TIME_NOW, NSEC_PER_SEC), dispatch_get_main_queue(), ^{
			self->_removing = NO;
			container.transform = chrome.transform = CGAffineTransformIdentity;
			container.alpha = chrome.alpha = 1;
		});
	}];
}

- (void)showGallery {
	if (!_editing || _gallery || _dragID) return;
	NSMutableSet *present = [NSMutableSet new];
	for (CCUIContentModuleContainerView *view in self.containers) [present addObject:view.moduleIdentifier];
	CCEGallery *gallery = [[CCEGallery alloc] initWithModules:[CCEModuleInfo availableExcluding:present]];
	__weak typeof(self) weakSelf = self;
	gallery.onPick = ^(CCEModuleInfo *module) {
		typeof(self) self = weakSelf;
		if (!self) return;
		self->_justAdded = module.identifier;
		// Pin the current layout so the new control goes into a gap instead of shifting everything.
		[CCEStore.shared saveItems:self.currentItems];
		[CCEStore.shared addModule:module.identifier];
		[self reloadModules];
	};
	gallery.onReset = ^{
		[CCEStore.shared reset];
		[weakSelf reloadModules];
	};
	gallery.onClose = ^{
		typeof(self) self = weakSelf;
		if (self) self->_gallery = nil;
	};
	_gallery = gallery;
	[gallery presentInView:_overlay.view];
}

#pragma mark Dragging

- (BOOL)gestureRecognizer:(UIGestureRecognizer *)gesture shouldReceiveTouch:(UITouch *)touch {
	if (gesture.view == _canvas) return [touch.view isKindOfClass:CCETileChrome.class];
	// Long press on the background, not on a module.
	if (_editing) return NO;
	Class cls = NSClassFromString(@"CCUIContentModuleContainerView");
	for (UIView *view = touch.view; view; view = view.superview) if ([view isKindOfClass:cls]) return NO;
	return YES;
}

- (BOOL)overrideFrame:(CGRect *)frame forSubview:(UIView *)subview {
	if (!_dragID || subview != _dragView) return NO;
	*frame = _dragFrame;
	return YES;
}

- (BOOL)startDrag:(NSString *)identifier at:(CGPoint)point resizing:(BOOL)resizing gesture:(UIGestureRecognizer *)gesture {
	UIView *view = [self containerFor:identifier];
	CCEItemMap *items = self.currentItems;
	if (_dragID || _removing || !view || !items[identifier]) return NO;
	_base = items;
	_startRect = _targetRect = CCEUnbox(items[identifier]);
	_startFrame = _dragFrame = [self.grid frameForSubview:view];
	_startPoint = point;
	_grabOffset = CGPointMake(point.x - CGRectGetMidX(_dragFrame), point.y - CGRectGetMidY(_dragFrame));
	_dragView = view;
	_dragID = identifier;
	_resizing = resizing;
	_dragGesture = gesture;
	[_tick prepare];

	CCETileChrome *chrome = _chromes[identifier];
	[_canvas bringSubviewToFront:chrome];
	view.layer.zPosition = 10;
	for (UIView *v in @[view, chrome]) [v.layer removeAnimationForKey:@"CCEJiggle"];
	if (!resizing) {
		[[[UIImpactFeedbackGenerator alloc] initWithStyle:UIImpactFeedbackStyleMedium] impactOccurred];
		[UIView animateWithDuration:0.2 animations:^{
			view.transform = chrome.transform = CGAffineTransformMakeScale(1.07, 1.07);
			view.alpha = 0.9;
		}];
	}
	return YES;
}

// Puts the tile at _dragFrame immediately and, if the target cell changed, reflows the others around it.
- (void)moveDragTo:(CGRect)frame target:(CCERect)target {
	_dragFrame = frame;
	UIView *view = _dragView;
	CCETileChrome *chrome = _chromes[_dragID];
	for (UIView *v in @[view ?: chrome, chrome]) {
		v.bounds = CGRectMake(0, 0, frame.size.width, frame.size.height);
		v.center = CGPointMake(CGRectGetMidX(frame), CGRectGetMidY(frame));
		[v layoutIfNeeded];
	}
	if (!memcmp(&target, &_targetRect, sizeof(target))) return;
	_targetRect = target;
	[_tick selectionChanged];
	[_tick prepare];
	NSMutableDictionary *items = [_base mutableCopy]; // always from the start, so moving back undoes it
	items[_dragID] = CCEBox(target);
	CCEStore.shared.preview = CCEResolve(items, _dragID, _resizing ? NULL : &_startRect, self.columns, NO);
	[self relayoutAnimated:YES];
}

- (void)finishDrag:(BOOL)commit {
	NSString *identifier = _dragID;
	UIView *view = _dragView;
	CCETileChrome *chrome = _chromes[identifier];
	BOOL changed = memcmp(&_startRect, &_targetRect, sizeof(CCERect)) != 0;
	CCEItemMap *preview = CCEStore.shared.preview;
	[_autoscroll invalidate];
	_autoscroll = nil;
	_dragID = nil;
	_dragView = nil;
	_base = nil;
	CCEStore.shared.preview = nil;
	if (commit && changed && preview) [CCEStore.shared saveItems:CCEResolve(preview, nil, NULL, self.columns, YES)];
	[UIView animateWithDuration:0.25 animations:^{
		view.transform = chrome.transform = CGAffineTransformIdentity;
		view.alpha = 1;
	}];
	[self relayoutAnimated:YES];
	view.layer.zPosition = 0;
	if (view && chrome && _editing) [self jiggle:view with:chrome];
}

- (void)dragged:(UILongPressGestureRecognizer *)gesture {
	CGPoint point = [gesture locationInView:self.grid];
	switch (gesture.state) {
		case UIGestureRecognizerStateBegan: {
			UIView *hit = [_canvas hitTest:[gesture locationInView:_canvas] withEvent:nil];
			if (![hit isKindOfClass:CCETileChrome.class]) return;
			if (![self startDrag:((CCETileChrome *)hit).identifier at:point resizing:NO gesture:gesture]) return;
			_autoscroll = [CADisplayLink displayLinkWithTarget:self selector:@selector(autoscroll:)];
			[_autoscroll addToRunLoop:NSRunLoop.mainRunLoop forMode:NSRunLoopCommonModes];
			break;
		}
		case UIGestureRecognizerStateChanged:
			if (_dragGesture == gesture && _dragID) [self dragTo:point];
			break;
		case UIGestureRecognizerStateEnded:
		case UIGestureRecognizerStateCancelled:
		case UIGestureRecognizerStateFailed:
			if (_dragGesture == gesture && _dragID) [self finishDrag:gesture.state == UIGestureRecognizerStateEnded];
			break;
		default: break;
	}
}

- (CGSize)pitch:(CGRect *)firstCell {
	CGRect a = [self.grid frameForLayoutRect:(CCUILayoutRect){{0, 0}, {1, 1}}], b = [self.grid frameForLayoutRect:(CCUILayoutRect){{1, 1}, {1, 1}}];
	if (firstCell) *firstCell = a;
	return CGSizeMake(MAX(b.origin.x - a.origin.x, 1), MAX(b.origin.y - a.origin.y, 1));
}

- (BOOL)isRTL { return UIApplication.sharedApplication.userInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft; }

- (void)dragTo:(CGPoint)point {
	CGRect frame = _startFrame, first;
	frame.origin = CGPointMake(point.x - _grabOffset.x - frame.size.width / 2, point.y - _grabOffset.y - frame.size.height / 2);
	CGSize pitch = [self pitch:&first];
	CGFloat leading = self.isRTL ? self.grid.bounds.size.width - CGRectGetMaxX(frame) : frame.origin.x;

	int lastRow = 0;
	for (NSString *identifier in _base) {
		CCERect r = CCEUnbox(_base[identifier]);
		if (![identifier isEqualToString:_dragID]) lastRow = MAX(lastRow, r.y + r.h);
	}
	CCERect target = _startRect;
	target.x = MAX(0, MIN(self.columns - target.w, (int)lround((leading - first.origin.x) / pitch.width)));
	target.y = MAX(0, MIN(lastRow, (int)lround((frame.origin.y - first.origin.y) / pitch.height) - self.rowOffset));
	[self moveDragTo:frame target:target];
}

- (void)autoscroll:(CADisplayLink *)link {
	UIScrollView *scroll = _overlay.overlayScrollView;
	if (!_dragID || !scroll.window) return;
	CGFloat y = [_dragGesture locationInView:_overlay.view].y, height = _overlay.view.bounds.size.height, zone = 90;
	CGFloat speed = y < zone ? (y - zone) / zone : (y > height - zone ? (y - height + zone) / zone : 0);
	if (speed == 0) return;
	CGFloat top = -scroll.adjustedContentInset.top, bottom = MAX(top, scroll.contentSize.height + scroll.adjustedContentInset.bottom - scroll.bounds.size.height);
	CGFloat offset = MAX(top, MIN(bottom, scroll.contentOffset.y + speed * 600 * (link.targetTimestamp - link.timestamp)));
	if (fabs(offset - scroll.contentOffset.y) < 0.1) return;
	scroll.contentOffset = CGPointMake(scroll.contentOffset.x, offset);
	[self dragTo:[_dragGesture locationInView:self.grid]];
}

#pragma mark Resizing

static CGFloat RubberBand(CGFloat value, CGFloat min, CGFloat max) {
	if (value < min) return min - (1 - 1 / ((min - value) * 0.55 / 60 + 1)) * 60 * 0.4;
	if (value > max) return max + (1 - 1 / ((value - max) * 0.55 / 60 + 1)) * 60 * 0.4;
	return value;
}

- (void)resized:(UILongPressGestureRecognizer *)gesture {
	CGPoint point = [gesture locationInView:self.grid];
	if (gesture.state == UIGestureRecognizerStateBegan) {
		[self startDrag:((CCETileChrome *)gesture.view.superview).identifier at:point resizing:YES gesture:gesture];
		return;
	}
	if (!_dragID || _dragGesture != gesture) return;
	if (gesture.state != UIGestureRecognizerStateChanged) {
		[self finishDrag:gesture.state == UIGestureRecognizerStateEnded];
		return;
	}

	CCUILayoutSize natural = [CCEStore.shared naturalSizeForIdentifier:_dragID];
	int w[CCE_MAX_SIZES], h[CCE_MAX_SIZES];
	int count = cce_allowed_sizes((int)natural.width, (int)natural.height, self.columns, w, h);
	CGRect cell;
	CGSize pitch = [self pitch:&cell], gap = CGSizeMake(pitch.width - cell.size.width, pitch.height - cell.size.height);
	int minW = w[0], maxW = w[0], minH = h[0], maxH = h[0];
	for (int i = 1; i < count; i++) {
		minW = MIN(minW, w[i]); maxW = MAX(maxW, w[i]);
		minH = MIN(minH, h[i]); maxH = MAX(maxH, h[i]);
	}
	CGFloat dx = (point.x - _startPoint.x) * (self.isRTL ? -1 : 1), dy = point.y - _startPoint.y;
	CGFloat width = RubberBand(_startFrame.size.width + dx, minW * pitch.width - gap.width, maxW * pitch.width - gap.width);
	CGFloat height = RubberBand(_startFrame.size.height + dy, minH * pitch.height - gap.height, maxH * pitch.height - gap.height);

	int pick = cce_nearest_size((width + gap.width) / pitch.width, (height + gap.height) / pitch.height, w, h, count);
	CCERect target = _startRect;
	target.w = w[pick];
	target.h = h[pick];
	target.x = MIN(target.x, self.columns - target.w);

	CGRect frame = CGRectMake(self.isRTL ? CGRectGetMaxX(_startFrame) - width : _startFrame.origin.x, _startFrame.origin.y, width, height);
	// At the trailing edge the tile has to grow the other way.
	CGFloat overflow = _startRect.x * pitch.width + width + gap.width - self.columns * pitch.width;
	if (overflow > 0) frame.origin.x += self.isRTL ? overflow : -overflow;
	[self moveDragTo:frame target:target];
}
@end
