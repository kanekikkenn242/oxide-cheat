// language: Objective-C, file: src/overlay.h
#pragma once
#import <UIKit/UIKit.h>

// transparent esp canvas, never interactive
@interface OCDESPView : UIView
- (void)refresh;
@end

// full-screen freecam touch surface: virtual stick + vertical buttons + look
@interface OCDFreecamView : UIView
- (void)resetInput;
@end
