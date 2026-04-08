#import <Foundation/Foundation.h>

@interface ConversationStore : NSObject

+ (ConversationStore *)sharedStore;

- (NSArray *)allConversations;
- (NSDictionary *)conversationWithId:(NSString *)conversationId;
- (NSDictionary *)createConversation;
- (void)renameConversation:(NSString *)conversationId title:(NSString *)title;
- (void)deleteConversation:(NSString *)conversationId;
- (void)updatePreview:(NSString *)conversationId text:(NSString *)text;
- (void)touchConversation:(NSString *)conversationId;

- (NSString *)historyKeyForConversationId:(NSString *)conversationId;
- (NSString *)displayMessagesKeyForConversationId:(NSString *)conversationId;

@end
