#import "ChatService.h"

static const NSInteger kMaxHistoryCount = 20;
static const NSTimeInterval kTokenInterval = 0.05;

static NSString *RelicNormalizedConversationTitle(NSString *title)
{
    if (![title length]) return nil;

    NSString *normalized = [title stringByReplacingOccurrencesOfString:@"\r" withString:@" "];
    normalized = [normalized stringByReplacingOccurrencesOfString:@"\n" withString:@" "];
    normalized = [normalized stringByReplacingOccurrencesOfString:@"\"" withString:@""];
    normalized = [normalized stringByReplacingOccurrencesOfString:@"'" withString:@""];
    normalized = [normalized stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];

    while ([normalized hasPrefix:@"《"] || [normalized hasPrefix:@"“"] || [normalized hasPrefix:@"["]) {
        normalized = [[normalized substringFromIndex:1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }
    while ([normalized hasSuffix:@"》"] || [normalized hasSuffix:@"”"] || [normalized hasSuffix:@"]"]) {
        normalized = [[normalized substringToIndex:[normalized length] - 1] stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }

    if ([normalized length] > 24) {
        normalized = [normalized substringToIndex:24];
        normalized = [normalized stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
    }

    return [normalized length] > 0 ? normalized : nil;
}

@implementation ChatService {
    NSMutableArray   *_history;
    NSURLConnection  *_connection;
    NSMutableString  *_sseBuffer;
    NSMutableString  *_streamContent;
    NSMutableData    *_fallbackData;
    BOOL              _isStreaming;

    NSMutableArray   *_tokenQueue;
    BOOL              _streamDone;
    NSString         *_conversationId;
}

@synthesize conversationId = _conversationId;

- (id)initWithServerURL:(NSString *)url authToken:(NSString *)token conversationId:(NSString *)conversationId
{
    self = [super init];
    if (self) {
        _serverURL = [url copy];
        _authToken = [token copy];
        _conversationId = [conversationId length] > 0 ? [conversationId copy] : @"default";

        NSArray *saved = [[NSUserDefaults standardUserDefaults] arrayForKey:[self historyKey]];
        if ([saved count] > 0) {
            _history = [saved mutableCopy];
        } else {
            _history = [[NSMutableArray alloc] init];
            [_history addObject:[self systemMessage]];
        }
    }
    return self;
}

- (NSDictionary *)systemMessage
{
    return @{
        @"role": @"system",
        @"content": @"你是 RelicClaw，一个运行在 iOS 6 古董设备上的 AI 助手。"
                     "用简洁友好的中文回答，每次回复尽量控制在两三句话以内。"
    };
}

- (void)sendMessage:(NSString *)message
{
    [self cancelPendingDispatches];

    if (_connection) {
        [_connection cancel];
        _connection = nil;
    }

    NSDictionary *userMsg = @{ @"role": @"user", @"content": message };
    [_history addObject:userMsg];
    [self trimHistory];
    [self persistHistory];

    NSDictionary *body = @{
        @"model": @"openclaw:main",
        @"stream": @YES,
        @"messages": [_history copy]
    };

    NSError *jsonErr = nil;
    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:body options:0 error:&jsonErr];
    if (jsonErr) {
        [self failWithMessage:[jsonErr localizedDescription]];
        return;
    }

    NSString *endpoint = [_serverURL stringByAppendingString:@"/v1/chat/completions"];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:endpoint]
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:120.0];
    [req setHTTPMethod:@"POST"];
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    if ([_authToken length] > 0) {
        [req setValue:[@"Bearer " stringByAppendingString:_authToken]
            forHTTPHeaderField:@"Authorization"];
    }
    [req setHTTPBody:jsonData];

    _sseBuffer     = [[NSMutableString alloc] init];
    _streamContent = [[NSMutableString alloc] init];
    _tokenQueue    = [[NSMutableArray alloc] init];
    _fallbackData  = nil;
    _isStreaming   = YES;
    _streamDone    = NO;

    _connection = [[NSURLConnection alloc] initWithRequest:req delegate:self startImmediately:NO];
    [_connection scheduleInRunLoop:[NSRunLoop mainRunLoop] forMode:NSRunLoopCommonModes];
    [_connection start];
}

- (void)clearHistory
{
    [_history removeAllObjects];
    [_history addObject:[self systemMessage]];
    [self persistHistory];
}

- (void)requestShortTitleForUserMessage:(NSString *)userMessage
                         assistantReply:(NSString *)assistantReply
                             completion:(ChatServiceTitleCompletion)completion
{
    if (![userMessage length] || ![assistantReply length]) {
        if (completion) completion(nil);
        return;
    }

    NSDictionary *body = @{
        @"model": @"openclaw:main",
        @"stream": @NO,
        @"messages": @[
            @{
                @"role": @"system",
                @"content": @"你是一个会话标题生成器。请根据用户首轮任务生成一个非常短的标题。"
                             @"只返回标题本身，不要解释，不要引号，不要标点，控制在 2 到 6 个词或 12 个汉字以内。"
            },
            @{
                @"role": @"user",
                @"content": [NSString stringWithFormat:@"用户首条消息：%@\n助手首条回复：%@\n请给这个会话起标题。", userMessage, assistantReply]
            }
        ]
    };

    NSError *jsonErr = nil;
    NSData *jsonData = [NSJSONSerialization dataWithJSONObject:body options:0 error:&jsonErr];
    if (jsonErr || !jsonData) {
        if (completion) completion(nil);
        return;
    }

    NSString *endpoint = [_serverURL stringByAppendingString:@"/v1/chat/completions"];
    NSMutableURLRequest *req = [NSMutableURLRequest requestWithURL:[NSURL URLWithString:endpoint]
                                                       cachePolicy:NSURLRequestReloadIgnoringLocalCacheData
                                                   timeoutInterval:60.0];
    [req setHTTPMethod:@"POST"];
    [req setValue:@"application/json" forHTTPHeaderField:@"Content-Type"];
    if ([_authToken length] > 0) {
        [req setValue:[@"Bearer " stringByAppendingString:_authToken]
            forHTTPHeaderField:@"Authorization"];
    }
    [req setHTTPBody:jsonData];

    [NSURLConnection sendAsynchronousRequest:req
                                       queue:[NSOperationQueue mainQueue]
                           completionHandler:^(NSURLResponse *response, NSData *data, NSError *error) {
        if (error || !data) {
            if (completion) completion(nil);
            return;
        }

        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:data options:0 error:nil];
        if (![json isKindOfClass:[NSDictionary class]]) {
            if (completion) completion(nil);
            return;
        }

        NSArray *choices = [json objectForKey:@"choices"];
        NSString *content = nil;
        if ([choices count] > 0) {
            content = [[[choices objectAtIndex:0] objectForKey:@"message"] objectForKey:@"content"];
        }

        if (completion) {
            completion(RelicNormalizedConversationTitle(content));
        }
    }];
}

#pragma mark - Internal

- (void)trimHistory
{
    while ([_history count] > kMaxHistoryCount + 1) {
        [_history removeObjectAtIndex:1];
    }
}

- (void)persistHistory
{
    [[NSUserDefaults standardUserDefaults] setObject:[_history copy] forKey:[self historyKey]];
}

- (NSString *)historyKey
{
    return [NSString stringWithFormat:@"RelicClaw_ChatHistory_%@", _conversationId];
}

- (void)failWithMessage:(NSString *)msg
{
    if ([_delegate respondsToSelector:@selector(chatServiceDidFailWithError:)]) {
        [_delegate chatServiceDidFailWithError:msg];
    }
}

- (void)cancelPendingDispatches
{
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(dispatchNextToken)
                                               object:nil];
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(commitStreamContent)
                                               object:nil];
}

- (void)commitStreamContent
{
    NSString *finalText = [_streamContent copy];
    if ([finalText length] > 0) {
        NSDictionary *assistantMsg = @{ @"role": @"assistant", @"content": finalText };
        [_history addObject:assistantMsg];
        [self persistHistory];
    }
    if ([_delegate respondsToSelector:@selector(chatServiceDidFinishStreaming:)]) {
        [_delegate chatServiceDidFinishStreaming:finalText];
    }
}

#pragma mark - Token dispatch queue

- (void)enqueueTokenSnapshot
{
    NSString *snapshot = [_streamContent copy];
    [_tokenQueue addObject:snapshot];

    if ([_tokenQueue count] == 1) {
        [self dispatchNextToken];
    }
}

- (void)dispatchNextToken
{
    if ([_tokenQueue count] == 0) {
        if (_streamDone) {
            [self performSelector:@selector(commitStreamContent)
                       withObject:nil
                       afterDelay:kTokenInterval];
        }
        return;
    }

    NSString *text = [_tokenQueue objectAtIndex:0];
    [_tokenQueue removeObjectAtIndex:0];

    if ([_delegate respondsToSelector:@selector(chatServiceDidReceiveToken:)]) {
        [_delegate chatServiceDidReceiveToken:text];
    }

    if ([_tokenQueue count] > 0) {
        [self performSelector:@selector(dispatchNextToken)
                   withObject:nil
                   afterDelay:kTokenInterval];
    } else if (_streamDone) {
        [self performSelector:@selector(commitStreamContent)
                   withObject:nil
                   afterDelay:kTokenInterval];
    }
}

- (void)markStreamDone
{
    _streamDone = YES;
    if ([_tokenQueue count] == 0) {
        [self performSelector:@selector(commitStreamContent)
                   withObject:nil
                   afterDelay:kTokenInterval];
    }
}

#pragma mark - SSE Parsing

- (void)processSSEEvent:(NSString *)event
{
    NSArray *lines = [event componentsSeparatedByString:@"\n"];
    for (NSString *line in lines) {
        if (![line hasPrefix:@"data:"]) continue;

        NSString *payload = [[line substringFromIndex:5]
            stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceCharacterSet]];

        if ([payload length] == 0) continue;

        if ([payload isEqualToString:@"[DONE]"]) {
            [self markStreamDone];
            return;
        }

        NSData *jsonData = [payload dataUsingEncoding:NSUTF8StringEncoding];
        if (!jsonData) continue;

        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:jsonData options:0 error:nil];
        if (![json isKindOfClass:[NSDictionary class]]) continue;

        NSArray *choices = [json objectForKey:@"choices"];
        if ([choices count] == 0) continue;

        NSDictionary *delta = [[choices objectAtIndex:0] objectForKey:@"delta"];
        NSString *content = [delta objectForKey:@"content"];

        if ([content length] > 0) {
            [_streamContent appendString:content];
            [self enqueueTokenSnapshot];
        }
    }
}

#pragma mark - NSURLConnectionDataDelegate

- (void)connection:(NSURLConnection *)connection didReceiveResponse:(NSURLResponse *)response
{
    if ([response isKindOfClass:[NSHTTPURLResponse class]]) {
        NSString *ct = [[(NSHTTPURLResponse *)response allHeaderFields] objectForKey:@"Content-Type"];
        if (!ct) {
            NSDictionary *headers = [(NSHTTPURLResponse *)response allHeaderFields];
            for (NSString *key in headers) {
                if ([[key lowercaseString] isEqualToString:@"content-type"]) {
                    ct = [headers objectForKey:key];
                    break;
                }
            }
        }
        if (ct && [ct rangeOfString:@"text/event-stream"].location == NSNotFound) {
            _isStreaming = NO;
            _fallbackData = [[NSMutableData alloc] init];
        }
    }
}

- (void)connection:(NSURLConnection *)connection didReceiveData:(NSData *)data
{
    if (!_isStreaming) {
        [_fallbackData appendData:data];
        return;
    }

    NSString *chunk = [[NSString alloc] initWithData:data encoding:NSUTF8StringEncoding];
    if (!chunk) return;
    chunk = [chunk stringByReplacingOccurrencesOfString:@"\r\n" withString:@"\n"];
    [_sseBuffer appendString:chunk];

    NSRange range;
    while ((range = [_sseBuffer rangeOfString:@"\n\n"]).location != NSNotFound) {
        NSString *event = [_sseBuffer substringToIndex:range.location];
        [_sseBuffer deleteCharactersInRange:NSMakeRange(0, range.location + range.length)];
        [self processSSEEvent:event];
    }
}

- (void)connectionDidFinishLoading:(NSURLConnection *)connection
{
    _connection = nil;

    if (!_isStreaming && _fallbackData) {
        NSDictionary *json = [NSJSONSerialization JSONObjectWithData:_fallbackData options:0 error:nil];
        _fallbackData = nil;

        if (![json isKindOfClass:[NSDictionary class]]) {
            NSString *raw = [[NSString alloc] initWithData:_fallbackData encoding:NSUTF8StringEncoding];
            [self failWithMessage:raw ?: @"Invalid response"];
            return;
        }

        NSString *errField = [json objectForKey:@"error"];
        if (errField && [errField isKindOfClass:[NSString class]]) {
            [self failWithMessage:errField];
            return;
        }
        if (errField && [errField isKindOfClass:[NSDictionary class]]) {
            [self failWithMessage:[(NSDictionary *)errField objectForKey:@"message"] ?: @"Server error"];
            return;
        }

        NSArray *choices = [json objectForKey:@"choices"];
        NSString *content = nil;
        if ([choices count] > 0) {
            content = [[[choices objectAtIndex:0] objectForKey:@"message"] objectForKey:@"content"];
        }
        if (!content) {
            [self failWithMessage:@"No content in response"];
            return;
        }

        [_streamContent appendString:content];
        [self enqueueTokenSnapshot];
        [self markStreamDone];
        return;
    }

    if (!_streamDone) {
        if ([_streamContent length] > 0) {
            [self markStreamDone];
        } else {
            [self failWithMessage:@"Empty response"];
        }
    }
}

- (void)connection:(NSURLConnection *)connection didFailWithError:(NSError *)error
{
    _connection = nil;
    [self cancelPendingDispatches];

    if ([_streamContent length] > 0) {
        [self commitStreamContent];
    } else {
        [self failWithMessage:[error localizedDescription]];
    }
}

@end
