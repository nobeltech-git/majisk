#import "CCEGallery.h"

@interface CCEGalleryCell : UICollectionViewCell
@property (nonatomic, strong) UIView *tile;
@property (nonatomic, strong) UIImageView *iconView;
@property (nonatomic, strong) UILabel *label;
@end

@implementation CCEGalleryCell
- (instancetype)initWithFrame:(CGRect)frame {
	if ((self = [super initWithFrame:frame])) {
		_tile = [UIView new];
		_tile.backgroundColor = [UIColor colorWithWhite:1 alpha:0.13];
		_tile.layer.cornerRadius = 19;
		_tile.layer.cornerCurve = kCACornerCurveContinuous;
		_iconView = [UIImageView new];
		_iconView.contentMode = UIViewContentModeScaleAspectFit;
		_iconView.tintColor = UIColor.whiteColor;
		_label = [UILabel new];
		_label.font = [UIFont systemFontOfSize:12 weight:UIFontWeightMedium];
		_label.textColor = [UIColor colorWithWhite:1 alpha:0.8];
		_label.textAlignment = NSTextAlignmentCenter;
		_label.numberOfLines = 2;
		[self.contentView addSubview:_tile];
		[_tile addSubview:_iconView];
		[self.contentView addSubview:_label];
		self.isAccessibilityElement = YES;
		self.accessibilityTraits = UIAccessibilityTraitButton;
	}
	return self;
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGFloat width = self.contentView.bounds.size.width, side = MIN(width, 70);
	_tile.bounds = CGRectMake(0, 0, side, side);
	_tile.center = CGPointMake(width / 2, side / 2);
	_iconView.frame = CGRectMake((side - 32) / 2, (side - 32) / 2, 32, 32);
	CGSize fit = [_label sizeThatFits:CGSizeMake(width, 34)];
	_label.frame = CGRectMake(0, side + 6, width, MIN(fit.height, 34));
}

- (void)setHighlighted:(BOOL)highlighted {
	[super setHighlighted:highlighted];
	[UIView animateWithDuration:0.2 delay:0 options:UIViewAnimationOptionBeginFromCurrentState | UIViewAnimationOptionAllowUserInteraction animations:^{
		self.tile.transform = highlighted ? CGAffineTransformMakeScale(0.92, 0.92) : CGAffineTransformIdentity;
		self.tile.backgroundColor = [UIColor colorWithWhite:1 alpha:highlighted ? 0.25 : 0.13];
	} completion:nil];
}
@end

@interface CCEGallery () <UICollectionViewDataSource, UICollectionViewDelegateFlowLayout>
@end

@implementation CCEGallery {
	NSArray<CCEModuleInfo *> *_modules;
	UIView *_dim, *_grabber;
	UIVisualEffectView *_sheet;
	UILabel *_title, *_empty;
	UIButton *_close, *_reset;
	UICollectionView *_grid;
	BOOL _closing;
}

- (instancetype)initWithModules:(NSArray<CCEModuleInfo *> *)modules {
	if (!(self = [super initWithFrame:CGRectZero])) return nil;
	_modules = [modules copy];
	self.overrideUserInterfaceStyle = UIUserInterfaceStyleDark;
	self.accessibilityViewIsModal = YES;

	_dim = [UIView new];
	_dim.backgroundColor = [UIColor colorWithWhite:0 alpha:0.35];
	[_dim addGestureRecognizer:[[UITapGestureRecognizer alloc] initWithTarget:self action:@selector(dismiss)]];
	[self addSubview:_dim];

	_sheet = [[UIVisualEffectView alloc] initWithEffect:[UIBlurEffect effectWithStyle:UIBlurEffectStyleSystemMaterialDark]];
	_sheet.clipsToBounds = YES;
	_sheet.layer.cornerRadius = 38;
	_sheet.layer.cornerCurve = kCACornerCurveContinuous;
	_sheet.layer.maskedCorners = kCALayerMinXMinYCorner | kCALayerMaxXMinYCorner;
	[self addSubview:_sheet];

	UICollectionViewFlowLayout *flow = [UICollectionViewFlowLayout new];
	flow.minimumInteritemSpacing = 10;
	flow.minimumLineSpacing = 16;
	_grid = [[UICollectionView alloc] initWithFrame:CGRectZero collectionViewLayout:flow];
	_grid.backgroundColor = UIColor.clearColor;
	_grid.alwaysBounceVertical = YES;
	_grid.dataSource = self;
	_grid.delegate = self;
	[_grid registerClass:CCEGalleryCell.class forCellWithReuseIdentifier:@"cell"];
	[_sheet.contentView addSubview:_grid];

	_grabber = [UIView new];
	_grabber.backgroundColor = [UIColor colorWithWhite:1 alpha:0.3];
	_grabber.layer.cornerRadius = 2.5;
	[_sheet.contentView addSubview:_grabber];

	_title = [UILabel new];
	_title.text = @"Add a Control";
	_title.font = [UIFont systemFontOfSize:20 weight:UIFontWeightBold];
	_title.textColor = UIColor.whiteColor;
	[_sheet.contentView addSubview:_title];

	_empty = [UILabel new];
	_empty.text = @"All controls are already in Control Center.";
	_empty.font = [UIFont systemFontOfSize:15];
	_empty.textColor = [UIColor colorWithWhite:1 alpha:0.55];
	_empty.textAlignment = NSTextAlignmentCenter;
	_empty.numberOfLines = 0;
	_empty.hidden = modules.count > 0;
	[_sheet.contentView addSubview:_empty];

	_close = [UIButton buttonWithType:UIButtonTypeSystem];
	[_close setImage:[UIImage systemImageNamed:@"xmark" withConfiguration:[UIImageSymbolConfiguration configurationWithPointSize:13 weight:UIImageSymbolWeightBold]] forState:UIControlStateNormal];
	_close.tintColor = [UIColor colorWithWhite:1 alpha:0.7];
	_close.backgroundColor = [UIColor colorWithWhite:1 alpha:0.14];
	_close.layer.cornerRadius = 15;
	_close.accessibilityLabel = @"Close";
	[_close addTarget:self action:@selector(dismiss) forControlEvents:UIControlEventTouchUpInside];
	[_sheet.contentView addSubview:_close];

	// The menu doubles as the confirmation.
	_reset = [UIButton buttonWithType:UIButtonTypeSystem];
	[_reset setTitle:@"Reset" forState:UIControlStateNormal];
	_reset.titleLabel.font = [UIFont systemFontOfSize:15 weight:UIFontWeightSemibold];
	_reset.tintColor = [UIColor colorWithWhite:1 alpha:0.7];
	__weak typeof(self) weakSelf = self;
	UIAction *reset = [UIAction actionWithTitle:@"Reset Layout" image:[UIImage systemImageNamed:@"arrow.counterclockwise"] identifier:nil handler:^(UIAction *action) {
		typeof(self) strongSelf = weakSelf;
		if (strongSelf.onReset) strongSelf.onReset();
		[strongSelf dismiss];
	}];
	reset.attributes = UIMenuElementAttributesDestructive;
	_reset.menu = [UIMenu menuWithTitle:@"Restores the original sizes, positions and built-in controls." children:@[reset]];
	_reset.showsMenuAsPrimaryAction = YES;
	[_sheet.contentView addSubview:_reset];

	[_sheet addGestureRecognizer:[[UIPanGestureRecognizer alloc] initWithTarget:self action:@selector(pan:)]];
	return self;
}

- (void)layoutSubviews {
	[super layoutSubviews];
	CGRect bounds = self.bounds;
	_dim.frame = bounds;
	CGFloat height = MIN(bounds.size.height * 0.68, 620), width = MIN(bounds.size.width, 560);
	// bounds + center, so an in-flight transform survives.
	_sheet.bounds = CGRectMake(0, 0, width, height);
	_sheet.center = CGPointMake(CGRectGetMidX(bounds), bounds.size.height - height / 2);
	_grabber.frame = CGRectMake((width - 36) / 2, 7, 36, 5);
	_title.frame = CGRectMake(24, 24, width - 170, 30);
	_close.frame = CGRectMake(width - 54, 24, 30, 30);
	_reset.frame = CGRectMake(width - 124, 24, 60, 30);
	_grid.frame = CGRectMake(0, 66, width, height - 66);
	_empty.frame = CGRectInset(_grid.frame, 40, 0);
	_grid.contentInset = UIEdgeInsetsMake(8, 24, self.safeAreaInsets.bottom + 16, 24);
}

- (void)presentInView:(UIView *)view {
	self.frame = view.bounds;
	self.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
	[view addSubview:self];
	[self layoutIfNeeded];
	_dim.alpha = 0;
	_sheet.transform = CGAffineTransformMakeTranslation(0, _sheet.bounds.size.height);
	[UIView animateWithDuration:0.45 delay:0 usingSpringWithDamping:0.9 initialSpringVelocity:0 options:UIViewAnimationOptionAllowUserInteraction animations:^{
		self->_dim.alpha = 1;
		self->_sheet.transform = CGAffineTransformIdentity;
	} completion:nil];
}

- (void)dismiss {
	if (_closing) return;
	_closing = YES;
	self.userInteractionEnabled = NO;
	if (self.onClose) self.onClose();
	[UIView animateWithDuration:0.3 delay:0 options:UIViewAnimationOptionCurveEaseIn | UIViewAnimationOptionBeginFromCurrentState animations:^{
		self->_dim.alpha = 0;
		self->_sheet.transform = CGAffineTransformMakeTranslation(0, self->_sheet.bounds.size.height);
	} completion:^(BOOL finished) { [self removeFromSuperview]; }];
}

- (void)pan:(UIPanGestureRecognizer *)pan {
	CGFloat y = [pan translationInView:self].y, velocity = [pan velocityInView:self].y;
	switch (pan.state) {
		case UIGestureRecognizerStateBegan:
		case UIGestureRecognizerStateChanged:
			_sheet.transform = CGAffineTransformMakeTranslation(0, MAX(y, 0));
			break;
		default:
			if (pan.state == UIGestureRecognizerStateEnded && (velocity > 800 || (y > _sheet.bounds.size.height * 0.35 && velocity > -200))) {
				[self dismiss];
			} else {
				[UIView animateWithDuration:0.35 delay:0 usingSpringWithDamping:0.85 initialSpringVelocity:0 options:0 animations:^{
					self->_sheet.transform = CGAffineTransformIdentity;
				} completion:nil];
			}
	}
}

#pragma mark Collection view

- (NSInteger)collectionView:(UICollectionView *)collectionView numberOfItemsInSection:(NSInteger)section { return (NSInteger)_modules.count; }

- (CGSize)collectionView:(UICollectionView *)collectionView layout:(UICollectionViewLayout *)layout sizeForItemAtIndexPath:(NSIndexPath *)indexPath {
	CGFloat available = collectionView.bounds.size.width - 48;
	NSInteger columns = MAX(4, (NSInteger)(available / 90));
	return CGSizeMake(floor((available - (columns - 1) * 10) / columns), 112);
}

- (UICollectionViewCell *)collectionView:(UICollectionView *)collectionView cellForItemAtIndexPath:(NSIndexPath *)indexPath {
	CCEGalleryCell *cell = [collectionView dequeueReusableCellWithReuseIdentifier:@"cell" forIndexPath:indexPath];
	CCEModuleInfo *module = _modules[(NSUInteger)indexPath.item];
	cell.iconView.image = module.icon;
	cell.label.text = module.name;
	cell.accessibilityLabel = module.name;
	[cell setNeedsLayout];
	return cell;
}

- (void)collectionView:(UICollectionView *)collectionView didSelectItemAtIndexPath:(NSIndexPath *)indexPath {
	if (_closing) return;
	if (self.onPick) self.onPick(_modules[(NSUInteger)indexPath.item]);
	[self dismiss];
}
@end
