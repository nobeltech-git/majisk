// CCEdit: edit Control Center in place on iOS 15 and 16.
#import "CCEEditor.h"
#import "CCEStore.h"
#import "CCETileLabels.h"
#import <objc/runtime.h>

static const void *kIsGrid = &kIsGrid;

@interface CCUIModuleCollectionViewController (CCEHooks)
- (void)_updateModuleControllers;
@end

static id IvarObject(id object, const char *name) {
	Ivar ivar = class_getInstanceVariable(object_getClass(object), name);
	return ivar ? object_getIvar(object, ivar) : nil;
}

#pragma mark Which modules, in which order

%hook CCUIModuleSettingsManager
- (NSArray *)orderedEnabledModuleIdentifiers {
	return [CCEStore.shared filterAndSort:%orig];
}
%end

#pragma mark Where they go

%hook CCUIModuleCollectionViewController
- (void)_refreshPositionProviders {
	// iPhone landscape is limited by height rather than width and keeps its stock packing.
	for (NSString *name in @[@"_portraitPositionProvider", @"_landscapePositionProvider"]) {
		CCUIControlCenterPositionProvider *provider = IvarObject(self, name.UTF8String);
		if (!provider) continue;
		NSUInteger columns = provider.maximumLayoutSize.width;
		objc_setAssociatedObject(provider, kIsGrid, @(columns >= 2 && columns <= 32), OBJC_ASSOCIATION_RETAIN_NONATOMIC);
	}
	%orig;
}

- (CCUILayoutSize)layoutSizeForModuleIdentifier:(NSString *)identifier forOrientation:(NSInteger)orientation {
	CCUILayoutSize size = %orig;
	[CCEStore.shared customSize:&size forIdentifier:identifier];
	return size;
}

- (void)_updateModuleControllers {
	%orig;
	CCEEditor *editor = CCEEditor.active;
	if (![editor ownsCollection:self]) return;
	// Control Center may put this off until it is closed; while editing it has to happen now.
	[self _populateModulesIfNecessary];
	[editor modulesDidChange];
}
%end

%hook CCUIControlCenterPositionProvider
- (void)regenerateRectsWithOrderedIdentifiers:(NSArray *)identifiers orderedSizes:(NSArray *)sizes {
	if (identifiers.count != sizes.count) { %orig; return; }
	CCEStore *store = CCEStore.shared;
	CCUILayoutSize limit = self.maximumLayoutSize;
	NSMutableArray *newSizes = [NSMutableArray arrayWithCapacity:sizes.count];
	[identifiers enumerateObjectsUsingBlock:^(NSString *identifier, NSUInteger i, BOOL *stop) {
		CCUILayoutSize size = [store sizeForIdentifier:identifier natural:[sizes[i] ccui_sizeValue]];
		// A module larger than the limit would never be placed.
		size.width = MIN(size.width, limit.width);
		size.height = MIN(size.height, limit.height);
		[newSizes addObject:[NSValue ccui_valueWithLayoutSize:size]];
	}];
	%orig(identifiers, newSizes);

	if (!store.hasCustomLayout || ![objc_getAssociatedObject(self, kIsGrid) boolValue]) return;
	Ivar sizeIvar = class_getInstanceVariable(object_getClass(self), "_layoutSize");
	Ivar rectsIvar = class_getInstanceVariable(object_getClass(self), "_rectByIdentifier");
	if (!sizeIvar || !rectsIvar) return;
	CCUILayoutSize layoutSize;
	NSDictionary *rects = [store layoutRectsForIdentifiers:identifiers sizes:newSizes columns:(int)limit.width layoutSize:&layoutSize];
	object_setIvarWithStrongDefault(self, rectsIvar, rects);
	*(CCUILayoutSize *)((uint8_t *)(__bridge void *)self + ivar_getOffset(sizeIvar)) = layoutSize;
}
%end

%hook CCUILayoutView
- (CGRect)frameForSubview:(UIView *)subview {
	CGRect frame;
	return [CCEEditor.active overrideFrame:&frame forSubview:subview] ? frame : %orig;
}
%end

#pragma mark Widened toggles

%hook CCUIButtonModuleView
- (void)layoutSubviews {
	CCEUpdateTileLabels(self);
	%orig;
}

- (void)setSelected:(BOOL)selected {
	%orig;
	CCEUpdateTileLabels(self);
}
%end

#pragma mark The pencil and the editing session

%hook CCUIModularControlCenterOverlayViewController
- (void)setPresentationState:(NSUInteger)state {
	%orig;
	[[CCEEditor editorForOverlay:self create:state == 2] presentationStateChanged];
}

- (void)viewWillLayoutSubviews {
	%orig;
	[[CCEEditor editorForOverlay:self create:NO] overlayDidLayout];
}

- (BOOL)gestureRecognizerShouldBegin:(UIGestureRecognizer *)gesture {
	if ([[CCEEditor editorForOverlay:self create:NO] blocksGesture:gesture]) return NO;
	return %orig;
}

- (void)moduleCollectionViewController:(id)controller willOpenExpandedModule:(id)module {
	%orig;
	[[CCEEditor editorForOverlay:self create:NO] setModuleExpanded:YES];
}

- (void)moduleCollectionViewController:(id)controller willCloseExpandedModule:(id)module {
	%orig;
	[[CCEEditor editorForOverlay:self create:NO] setModuleExpanded:NO];
}
%end

%ctor {
	// Already loaded on most devices, but hooks on a missing class would silently do nothing.
	[[NSBundle bundleWithPath:@"/System/Library/PrivateFrameworks/ControlCenterUI.framework"] load];
	%init;
}
