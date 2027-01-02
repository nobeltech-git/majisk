#import "CCEPrivate.h"

// Owns the pencil button and the editing session of one Control Center overlay. Main thread only.
@interface CCEEditor : NSObject
+ (CCEEditor *)editorForOverlay:(CCUIModularControlCenterOverlayViewController *)overlay create:(BOOL)create;
+ (CCEEditor *)active; // the editor that is currently editing, if any

@property (nonatomic, readonly) BOOL editing;

- (void)presentationStateChanged;
- (void)setModuleExpanded:(BOOL)expanded;
- (void)overlayDidLayout;
- (BOOL)blocksGesture:(UIGestureRecognizer *)gesture;

- (BOOL)ownsCollection:(CCUIModuleCollectionViewController *)controller;
- (void)modulesDidChange;
- (BOOL)overrideFrame:(CGRect *)frame forSubview:(UIView *)subview; // the tile under the finger
@end
