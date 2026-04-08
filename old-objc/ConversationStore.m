#import "ConversationStore.h"

static NSString *const kConversationsKey = @"RelicClaw_Conversations";
static NSString *const kMigrationKey = @"RelicClaw_ConversationsMigrated";
static NSString *const kLegacyHistoryKey = @"RelicClaw_ChatHistory";
static NSString *const kLegacyDisplayKey = @"RelicClaw_DisplayMessages";

static NSString *const kConversationIdKey = @"id";
static NSString *const kConversationTitleKey = @"title";
static NSString *const kConversationCreatedAtKey = @"createdAt";
static NSString *const kConversationUpdatedAtKey = @"updatedAt";
static NSString *const kConversationPreviewKey = @"preview";

static NSString *RelicNormalizedPreview(NSString *text)
{
    if (![text length]) return @"";

    NSString *preview = [text stringByReplacingOccurrencesOfString:@"\r" withString:@" "];
    preview = [preview stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    preview = [preview stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    if ([preview length] > 50) {
        preview = [[preview substringToIndex:50] stringByAppendingString:@"..."];
    }
    return preview;
}

@implementation ConversationStore {
    NSMutableArray *_conversations;
}

+ (ConversationStore *)sharedStore
{
    static ConversationStore *store = nil;
    static dispatch_once_t onceToken;
    dispatch_once(&onceToken, ^{
        store = [[ConversationStore alloc] init];
    });
    return store;
}

- (id)init
{
    self = [super init];
    if (self) {
        [self migrateLegacyDataIfNeeded];

        NSArray *saved = [[NSUserDefaults standardUserDefaults] arrayForKey:kConversationsKey];
        if ([saved count] > 0) {
            _conversations = [saved mutableCopy];
        } else {
            _conversations = [[NSMutableArray alloc] init];
        }
    }
    return self;
}

- (NSArray *)allConversations
{
    return [self sortedConversations:_conversations];
}

- (NSDictionary *)conversationWithId:(NSString *)conversationId
{
    if (![conversationId length]) return nil;

    for (NSDictionary *conversation in _conversations) {
        if ([[conversation objectForKey:kConversationIdKey] isEqualToString:conversationId]) {
            return conversation;
        }
    }
    return nil;
}

- (NSDictionary *)createConversation
{
    NSString *conversationId = [[NSUUID UUID] UUIDString];
    NSTimeInterval now = [[NSDate date] timeIntervalSince1970];

    NSDictionary *conversation = @{
        kConversationIdKey: conversationId,
        kConversationTitleKey: @"New Session",
        kConversationCreatedAtKey: @(now),
        kConversationUpdatedAtKey: @(now),
        kConversationPreviewKey: @""
    };

    [_conversations addObject:conversation];
    [self saveConversations];
    return conversation;
}

- (void)renameConversation:(NSString *)conversationId title:(NSString *)title
{
    NSString *trimmedTitle = [title stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if (![conversationId length] || ![trimmedTitle length]) return;

    NSUInteger index = [self indexOfConversation:conversationId];
    if (index == NSNotFound) return;

    NSDictionary *conversation = [_conversations objectAtIndex:index];
    NSMutableDictionary *updated = [conversation mutableCopy];
    [updated setObject:trimmedTitle forKey:kConversationTitleKey];
    [updated setObject:@([[NSDate date] timeIntervalSince1970]) forKey:kConversationUpdatedAtKey];

    [_conversations replaceObjectAtIndex:index withObject:updated];
    [self saveConversations];
}

- (void)deleteConversation:(NSString *)conversationId
{
    if (![conversationId length]) return;

    NSUInteger index = [self indexOfConversation:conversationId];
    if (index == NSNotFound) return;

    [_conversations removeObjectAtIndex:index];

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults removeObjectForKey:[self historyKeyForConversationId:conversationId]];
    [defaults removeObjectForKey:[self displayMessagesKeyForConversationId:conversationId]];

    [self saveConversations];
}

- (void)updatePreview:(NSString *)conversationId text:(NSString *)text
{
    if (![conversationId length]) return;

    NSUInteger index = [self indexOfConversation:conversationId];
    if (index == NSNotFound) return;

    NSDictionary *conversation = [_conversations objectAtIndex:index];
    NSMutableDictionary *updated = [conversation mutableCopy];
    [updated setObject:RelicNormalizedPreview(text) forKey:kConversationPreviewKey];
    [updated setObject:@([[NSDate date] timeIntervalSince1970]) forKey:kConversationUpdatedAtKey];

    [_conversations replaceObjectAtIndex:index withObject:updated];
    [self saveConversations];
}

- (void)touchConversation:(NSString *)conversationId
{
    if (![conversationId length]) return;

    NSUInteger index = [self indexOfConversation:conversationId];
    if (index == NSNotFound) return;

    NSDictionary *conversation = [_conversations objectAtIndex:index];
    NSMutableDictionary *updated = [conversation mutableCopy];
    [updated setObject:@([[NSDate date] timeIntervalSince1970]) forKey:kConversationUpdatedAtKey];

    [_conversations replaceObjectAtIndex:index withObject:updated];
    [self saveConversations];
}

- (NSString *)historyKeyForConversationId:(NSString *)conversationId
{
    return [NSString stringWithFormat:@"RelicClaw_ChatHistory_%@", conversationId];
}

- (NSString *)displayMessagesKeyForConversationId:(NSString *)conversationId
{
    return [NSString stringWithFormat:@"RelicClaw_DisplayMessages_%@", conversationId];
}

#pragma mark - Internal

- (NSUInteger)indexOfConversation:(NSString *)conversationId
{
    NSUInteger count = [_conversations count];
    for (NSUInteger i = 0; i < count; i++) {
        NSDictionary *conversation = [_conversations objectAtIndex:i];
        if ([[conversation objectForKey:kConversationIdKey] isEqualToString:conversationId]) {
            return i;
        }
    }
    return NSNotFound;
}

- (NSArray *)sortedConversations:(NSArray *)conversations
{
    return [conversations sortedArrayUsingComparator:^NSComparisonResult(id obj1, id obj2) {
        NSDictionary *left = (NSDictionary *)obj1;
        NSDictionary *right = (NSDictionary *)obj2;

        NSTimeInterval leftUpdated = [[left objectForKey:kConversationUpdatedAtKey] doubleValue];
        NSTimeInterval rightUpdated = [[right objectForKey:kConversationUpdatedAtKey] doubleValue];
        if (leftUpdated > rightUpdated) return NSOrderedAscending;
        if (leftUpdated < rightUpdated) return NSOrderedDescending;

        NSTimeInterval leftCreated = [[left objectForKey:kConversationCreatedAtKey] doubleValue];
        NSTimeInterval rightCreated = [[right objectForKey:kConversationCreatedAtKey] doubleValue];
        if (leftCreated > rightCreated) return NSOrderedAscending;
        if (leftCreated < rightCreated) return NSOrderedDescending;

        return NSOrderedSame;
    }];
}

- (void)saveConversations
{
    NSArray *sorted = [self sortedConversations:_conversations];
    _conversations = [sorted mutableCopy];

    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    [defaults setObject:sorted forKey:kConversationsKey];
    [defaults synchronize];
}

- (void)migrateLegacyDataIfNeeded
{
    NSUserDefaults *defaults = [NSUserDefaults standardUserDefaults];
    if ([defaults boolForKey:kMigrationKey]) return;

    NSArray *savedConversations = [defaults arrayForKey:kConversationsKey];
    if ([savedConversations count] > 0) {
        [defaults setBool:YES forKey:kMigrationKey];
        [defaults synchronize];
        return;
    }

    NSArray *legacyHistory = [defaults arrayForKey:kLegacyHistoryKey];
    NSArray *legacyDisplay = [defaults arrayForKey:kLegacyDisplayKey];

    if ([legacyHistory count] > 0 || [legacyDisplay count] > 0) {
        NSString *conversationId = @"legacy";
        NSTimeInterval now = [[NSDate date] timeIntervalSince1970];
        NSString *preview = [self previewForLegacyDisplayMessages:legacyDisplay history:legacyHistory];

        NSDictionary *conversation = @{
            kConversationIdKey: conversationId,
            kConversationTitleKey: @"旧对话",
            kConversationCreatedAtKey: @(now),
            kConversationUpdatedAtKey: @(now),
            kConversationPreviewKey: preview ?: @""
        };

        [defaults setObject:@[conversation] forKey:kConversationsKey];
        if ([legacyHistory count] > 0) {
            [defaults setObject:legacyHistory forKey:[self historyKeyForConversationId:conversationId]];
        }
        if ([legacyDisplay count] > 0) {
            [defaults setObject:legacyDisplay forKey:[self displayMessagesKeyForConversationId:conversationId]];
        }

        [defaults removeObjectForKey:kLegacyHistoryKey];
        [defaults removeObjectForKey:kLegacyDisplayKey];
    }

    [defaults setBool:YES forKey:kMigrationKey];
    [defaults synchronize];
}

- (NSString *)previewForLegacyDisplayMessages:(NSArray *)displayMessages history:(NSArray *)history
{
    if ([displayMessages count] > 0) {
        NSDictionary *lastDisplay = [displayMessages lastObject];
        return RelicNormalizedPreview([lastDisplay objectForKey:@"text"]);
    }

    NSInteger index = (NSInteger)[history count] - 1;
    while (index >= 0) {
        NSDictionary *message = [history objectAtIndex:(NSUInteger)index];
        NSString *role = [message objectForKey:@"role"];
        if (![role isEqualToString:@"system"]) {
            return RelicNormalizedPreview([message objectForKey:@"content"]);
        }
        index--;
    }

    return @"";
}

@end
