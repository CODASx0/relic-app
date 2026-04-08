#import <Foundation/Foundation.h>

@protocol ChatServiceDelegate <NSObject>
- (void)chatServiceDidReceiveToken:(NSString *)fullTextSoFar;
- (void)chatServiceDidFinishStreaming:(NSString *)finalText;
- (void)chatServiceDidFailWithError:(NSString *)error;
@end

@interface ChatService : NSObject

@property (nonatomic, weak) id<ChatServiceDelegate> delegate;
@property (nonatomic, copy) NSString *serverURL;
@property (nonatomic, copy) NSString *authToken;

- (id)initWithServerURL:(NSString *)url authToken:(NSString *)token;
- (void)sendMessage:(NSString *)message;
- (void)clearHistory;

@end
