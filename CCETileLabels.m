#import "CCETileLabels.h"
#import "CCEStore.h"
#import "CCEModuleInfo.h"
#import <objc/runtime.h>

@interface CCETileLabelView : UIStackView
@property (nonatomic, strong) UILabel *title, *state;
@end

@implementation CCETileLabelView
- (instancetype)init {
	if ((self = [super initWithFrame:CGRectZero])) {
		_title = [UILabel new];
		_title.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
		_title.adjustsFontSizeToFitWidth = YES;
		_title.minimumScaleFactor = 0.8;
		_state = [UILabel new];
		_state.font = [UIFont systemFontOfSize:13];
		self.axis = UILayoutConstraintAxisVertical;
		self.userInteractionEnabled = NO;
		[self addArrangedSubview:_title];
		[self addArrangedSubview:_state];
	}
	return self;
}
@end

static const void *kLabels = &kLabels;

static CCUIContentModuleContainerView *ContainerOf(UIView *view) {
	Class cls = NSClassFromString(@"CCUIContentModuleContainerView");
	while (view && ![view isKindOfClass:cls]) view = view.superview;
	return (CCUIContentModuleContainerView *)view;
}

static BOOL IsToggle(UIView *view) {
	Class cls = NSClassFromString(@"CCUIToggleViewController");
	for (UIResponder *r = view; r; r = r.nextResponder) {
		if ([r isKindOfClass:UIViewController.class]) return [r isKindOfClass:cls];
	}
	return NO;
}

void CCEUpdateTileLabels(CCUIButtonModuleView *button) {
	CCETileLabelView *labels = objc_getAssociatedObject(button, kLabels);
	CGSize size = button.bounds.size;
	CCUIContentModuleContainerView *container = ContainerOf(button);
	CCUILayoutView *grid = (CCUILayoutView *)container.superview;
	CGFloat cell = 0;

	// Only plain 1x1 modules that fill their own tile; an expanded module has left its container.
	if (container && [grid respondsToSelector:@selector(frameForLayoutRect:)] && fabs(size.width - container.bounds.size.width) < 2) {
		CCUILayoutSize natural = [CCEStore.shared naturalSizeForIdentifier:container.moduleIdentifier];
		if (natural.width == 1 && natural.height == 1) cell = [grid frameForLayoutRect:(CCUILayoutRect){{0, 0}, {1, 1}}].size.width;
	}

	if (cell <= 0 || size.width < cell * 1.5) {
		if (labels) {
			[labels removeFromSuperview];
			objc_setAssociatedObject(button, kLabels, nil, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
			button.contentEdgeInsets = NSDirectionalEdgeInsetsZero;
		}
		return;
	}

	if (!labels) {
		labels = [CCETileLabelView new];
		labels.title.text = [CCEModuleInfo infoForIdentifier:container.moduleIdentifier].name;
		objc_setAssociatedObject(button, kLabels, labels, OBJC_ASSOCIATION_RETAIN_NONATOMIC);
		[button addSubview:labels];
	}

	BOOL tall = size.height >= cell * 1.5;
	BOOL rtl = button.effectiveUserInterfaceLayoutDirection == UIUserInterfaceLayoutDirectionRightToLeft;
	button.contentEdgeInsets = NSDirectionalEdgeInsetsMake(0, 0, tall ? size.height - cell : 0, size.width - cell);

	labels.state.hidden = !IsToggle(button);
	labels.state.text = button.selected ? @"On" : @"Off";
	labels.title.numberOfLines = tall ? 2 : 1;
	labels.title.textColor = button.selected ? [UIColor colorWithWhite:0 alpha:0.85] : UIColor.whiteColor;
	labels.state.textColor = button.selected ? [UIColor colorWithWhite:0 alpha:0.5] : [UIColor colorWithWhite:1 alpha:0.6];

	CGFloat leading = tall ? 16 : cell - 6, width = size.width - leading - 10;
	CGFloat height = [labels systemLayoutSizeFittingSize:CGSizeMake(width, 0) withHorizontalFittingPriority:UILayoutPriorityRequired verticalFittingPriority:UILayoutPriorityFittingSizeLevel].height;
	CGFloat y = tall ? size.height - height - 14 : (size.height - height) / 2;
	labels.frame = CGRectMake(rtl ? size.width - leading - width : leading, y, width, height);
	[button bringSubviewToFront:labels];
}
