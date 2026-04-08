#import <Foundation/Foundation.h>

@protocol ChatServiceDelegate <NSObject>
- (void)chatServiceDidReceiveToken:(NSString *)fullTextSoFar;
- (void)chatServiceDidFinishStreaming:(NSString *)finalText;
- (void)chatServiceDidFailWithError:(NSString *)error;
@end

typedef void (^ChatServiceTitleCompletion)(NSString *title);

@interface ChatService : NSObject

@property (nonatomic, weak) id<ChatServiceDelegate> delegate;
@property (nonatomic, copy) NSString *serverURL;
@property (nonatomic, copy) NSString *authToken;
@property (nonatomic, copy, readonly) NSString *conversationId;

- (id)initWithServerURL:(NSString *)url authToken:(NSString *)token conversationId:(NSString *)conversationId;
- (void)sendMessage:(NSString *)message;
- (void)clearHistory;
- (void)requestShortTitleForUserMessage:(NSString *)userMessage
                         assistantReply:(NSString *)assistantReply
                             completion:(ChatServiceTitleCompletion)completion;

@end
