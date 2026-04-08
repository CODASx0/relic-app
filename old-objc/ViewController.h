#import <UIKit/UIKit.h>
#import "ChatService.h"

@interface ViewController : UIViewController <UITextFieldDelegate, UIScrollViewDelegate, ChatServiceDelegate>

- (id)initWithConversationId:(NSString *)conversationId;

@end
