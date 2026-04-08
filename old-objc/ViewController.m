#import "ViewController.h"
#import "BubbleView.h"
#import "AquaSendButton.h"
#import "ChatService.h"
#import "ConversationStore.h"

static NSString *const kDefaultServerURL  = @"http://192.168.31.13:18789";
static NSString *const kDefaultAuthToken  = @"0f44a14079075fb0e5b07869325d17a81649de533670f129";
static NSString *const kServerURLKey      = @"RelicServerURL";
static NSString *const kAuthTokenKey      = @"RelicAuthToken";

static const NSInteger kMaxDisplayMessages = 200;
static const NSTimeInterval kStreamingRefreshInterval = 0.08;

static UIColor *ConversationBackgroundColor(void) {
    static UIColor *c = nil;
    if (!c) c = [UIColor whiteColor];
    return c;
}

static UIColor *RelicBubbleColor(void) {
    static UIColor *c = nil;
    if (!c) c = [UIColor colorWithRed:0.94 green:0.94 blue:0.94 alpha:1.0];
    return c;
}

static UIColor *UserBubbleColor(void) {
    static UIColor *c = nil;
    if (!c) c = [UIColor colorWithRed:0.749 green:0.859 blue:0.996 alpha:1.0];
    return c;
}

@implementation ViewController {
    UIScrollView *_scrollView;
    UIView       *_inputBar;
    UITextField  *_textField;
    UIButton     *_sendButton;
    CGFloat       _nextY;
    CGFloat       _margin;
    CGFloat       _maxBubbleW;
    CGFloat       _inputBarH;
    CGFloat       _keyboardH;

    ChatService      *_chatService;
    BubbleView       *_typingBubble;
    BOOL              _waitingForReply;
    NSMutableArray   *_displayMessages;

    /* Streaming state */
    BubbleView       *_streamingBubble;
    NSString         *_currentStreamText;
    BOOL              _streamRefreshScheduled;

    /* View-recycling fields */
    NSMutableArray      *_layoutCache;     /* array of {y, height} dicts, 1:1 with _displayMessages */
    NSMutableDictionary *_visibleBubbles;  /* index (NSNumber) → BubbleView currently on-screen */
    NSMutableArray      *_bubbleReusePool;
    NSInteger            _tiledRangeStart;
    NSInteger            _tiledRangeEnd;
    NSString            *_conversationId;
}

- (id)initWithConversationId:(NSString *)conversationId
{
    self = [super init];
    if (self) {
        _conversationId = [conversationId length] > 0 ? [conversationId copy] : @"default";
    }
    return self;
}

- (void)viewDidLoad
{
    [super viewDidLoad];

    self.navigationItem.title = @"";
    self.view.backgroundColor = ConversationBackgroundColor();

    // Init ChatService
    NSString *savedURL   = [[NSUserDefaults standardUserDefaults] stringForKey:kServerURLKey];
    NSString *savedToken = [[NSUserDefaults standardUserDefaults] stringForKey:kAuthTokenKey];
    if (!savedURL)   savedURL   = kDefaultServerURL;
    if (!savedToken) savedToken = kDefaultAuthToken;
    _chatService = [[ChatService alloc] initWithServerURL:savedURL
                                                authToken:savedToken
                                           conversationId:_conversationId];
    _chatService.delegate = self;

    CGFloat screenW = self.view.bounds.size.width;
    CGFloat screenH = self.view.bounds.size.height;
    _margin = 16.0;
    _maxBubbleW = screenW - _margin * 2;
    _inputBarH = 52.0;
    _keyboardH = 0;
    _nextY = 10.0;

    // Scroll view for messages
    _scrollView = [[UIScrollView alloc] initWithFrame:CGRectMake(0, 0, screenW,
                    screenH - _inputBarH)];
    _scrollView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _scrollView.backgroundColor = ConversationBackgroundColor();
    _scrollView.alwaysBounceVertical = YES;
    _scrollView.delegate = self;
    [self.view addSubview:_scrollView];

    // Input bar
    _inputBar = [[UIView alloc] initWithFrame:CGRectMake(0, screenH - _inputBarH,
                                                          screenW, _inputBarH)];
    _inputBar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    _inputBar.backgroundColor = [UIColor colorWithWhite:0.96 alpha:1.0];

    // Keep the input area neutral so the chat background does not tint it.
    CAGradientLayer *barGrad = [CAGradientLayer layer];
    barGrad.frame = _inputBar.bounds;
    barGrad.colors = @[
        (id)[UIColor colorWithRed:0.985 green:0.985 blue:0.985 alpha:1.0].CGColor,
        (id)[UIColor colorWithRed:0.94 green:0.94 blue:0.94 alpha:1.0].CGColor
    ];
    barGrad.startPoint = CGPointMake(0.5, 0);
    barGrad.endPoint = CGPointMake(0.5, 1);
    [_inputBar.layer insertSublayer:barGrad atIndex:0];

    // Inner shadow: inset 0 2px 2px rgba(255,255,255,0.25)
    CAGradientLayer *innerShadow = [CAGradientLayer layer];
    innerShadow.frame = _inputBar.bounds;
    innerShadow.colors = @[
        (id)[UIColor colorWithWhite:1.0 alpha:0.25].CGColor,
        (id)[UIColor colorWithWhite:1.0 alpha:0.0].CGColor
    ];
    innerShadow.startPoint = CGPointMake(0.5, 0);
    innerShadow.endPoint = CGPointMake(0.5, 1);
    innerShadow.locations = @[@0.0, @(4.0 / _inputBarH)];
    [_inputBar.layer addSublayer:innerShadow];

    // Top border line: #aaa
    UIView *topLine = [[UIView alloc] initWithFrame:CGRectMake(0, 0, screenW, 0.5)];
    topLine.backgroundColor = [UIColor colorWithRed:0.667 green:0.667 blue:0.667 alpha:1.0];
    topLine.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    [_inputBar addSubview:topLine];

    CGFloat btnW = 54.0;
    CGFloat btnH = 36.0;
    CGFloat pad = 8.0;
    CGFloat tfH = 36.0;
    CGFloat tfX = pad;
    CGFloat tfY = (_inputBarH - tfH) / 2.0;
    CGFloat tfW = screenW - tfX - btnW - pad * 2;

    // Text field uses an opaque white fill so the blue-gray page background
    // does not bleed into the composer.
    _textField = [[UITextField alloc] initWithFrame:CGRectMake(tfX, tfY, tfW, tfH)];
    _textField.borderStyle = UITextBorderStyleNone;
    _textField.font = [UIFont systemFontOfSize:13];
    _textField.placeholder = @"Message...";
    _textField.returnKeyType = UIReturnKeySend;
    _textField.delegate = self;
    _textField.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _textField.backgroundColor = [UIColor colorWithWhite:1.0 alpha:1.0];
    _textField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;
    _textField.layer.cornerRadius = tfH / 2.0;
    _textField.layer.masksToBounds = YES;
    _textField.layer.borderColor = [UIColor colorWithWhite:0.72 alpha:1.0].CGColor;
    _textField.layer.borderWidth = 0.5;

    UIView *paddingView = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 14, tfH)];
    _textField.leftView = paddingView;
    _textField.leftViewMode = UITextFieldViewModeAlways;
    UIView *rightPad = [[UIView alloc] initWithFrame:CGRectMake(0, 0, 10, tfH)];
    _textField.rightView = rightPad;
    _textField.rightViewMode = UITextFieldViewModeAlways;

    [_inputBar addSubview:_textField];

    // Circular Aqua send button
    CGFloat btnX = screenW - btnW - pad;
    CGFloat btnY = (_inputBarH - btnH) / 2.0;
    _sendButton = [[AquaSendButton alloc] initWithFrame:CGRectMake(btnX, btnY, btnW, btnH)];
    _sendButton.autoresizingMask = UIViewAutoresizingFlexibleLeftMargin;
    [_sendButton addTarget:self action:@selector(sendTapped) forControlEvents:UIControlEventTouchUpInside];

    [_inputBar addSubview:_sendButton];

    [self.view addSubview:_inputBar];

    // Keyboard notifications
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(keyboardWillShow:)
                                                 name:UIKeyboardWillShowNotification
                                               object:nil];
    [[NSNotificationCenter defaultCenter] addObserver:self
                                             selector:@selector(keyboardWillHide:)
                                                 name:UIKeyboardWillHideNotification
                                               object:nil];

    // Tap to dismiss keyboard
    UITapGestureRecognizer *tap = [[UITapGestureRecognizer alloc] initWithTarget:self
                                                                         action:@selector(dismissKeyboard)];
    tap.cancelsTouchesInView = NO;
    [_scrollView addGestureRecognizer:tap];

    // Init layout cache and visible-bubbles tracking
    _layoutCache = [[NSMutableArray alloc] init];
    _visibleBubbles = [[NSMutableDictionary alloc] init];
    _bubbleReusePool = [[NSMutableArray alloc] init];
    _tiledRangeStart = NSNotFound;
    _tiledRangeEnd = NSNotFound;

    // Restore saved messages or show greeting
    NSArray *saved = [[NSUserDefaults standardUserDefaults] arrayForKey:[self displayMessagesKey]];
    if ([saved count] > 0) {
        _displayMessages = [saved mutableCopy];
        /* Batch-compute layouts only; views created lazily by tileVisibleBubbles */
        for (NSDictionary *m in _displayMessages) {
            [self appendLayoutForRecord:m];
        }
        _scrollView.contentSize = CGSizeMake(self.view.bounds.size.width, _nextY + 10);
        [self tileVisibleBubbles];
        [self scrollToBottom];
    } else {
        _displayMessages = [[NSMutableArray alloc] init];
        [self addBubbleWithSender:@"RelicClaw"
                             text:@"\xF0\x9F\x91\x8B Hello, world!"
                             side:BubbleSideLeft
                            color:RelicBubbleColor()];
    }
}

#pragma mark - Messages

- (NSString *)currentTimeString
{
    static NSDateFormatter *fmt = nil;
    if (!fmt) {
        fmt = [[NSDateFormatter alloc] init];
        [fmt setDateFormat:@"HH:mm"];
    }
    return [fmt stringFromDate:[NSDate date]];
}

/* ---------- Layout-only: compute bubble size without creating a view ---------- */

- (void)appendLayoutForRecord:(NSDictionary *)record
{
    CGFloat h = [BubbleView heightForText:[record objectForKey:@"text"]
                                   sender:[record objectForKey:@"sender"]
                                 maxWidth:_maxBubbleW];
    NSDictionary *layout = @{ @"y": @(_nextY), @"h": @(h) };
    [_layoutCache addObject:layout];
    _nextY += h + 14;
}

/* ---------- Public add / restore (data + layout only, no view) ---------- */

- (void)addBubbleWithSender:(NSString *)sender
                       text:(NSString *)text
                       side:(BubbleSide)side
                      color:(UIColor *)color
{
    NSString *time = [self currentTimeString];
    NSDictionary *record = @{
        @"sender": sender,
        @"text":   text,
        @"side":   @((int)side),
        @"time":   time
    };
    [_displayMessages addObject:record];
    [self appendLayoutForRecord:record];
    [self persistDisplayMessages];
    [self updateConversationPreviewWithText:text];
    _scrollView.contentSize = CGSizeMake(self.view.bounds.size.width, _nextY + 10);
    [self invalidateTiledRange];
    [self tileVisibleBubbles];
    [self scrollToBottom];
}

- (void)restoreBubbleWithSender:(NSString *)sender
                           time:(NSString *)time
                           text:(NSString *)text
                           side:(BubbleSide)side
                          color:(UIColor *)color
{
    /* layout already computed during batch restore — no-op here */
}

/* ---------- View recycling: tile only visible bubbles ---------- */

- (void)tileVisibleBubbles
{
    CGFloat viewportTop    = _scrollView.contentOffset.y;
    CGFloat viewportBottom = viewportTop + _scrollView.bounds.size.height;

    CGFloat buffer = _scrollView.bounds.size.height * 0.5;
    CGFloat rangeTop    = viewportTop - buffer;
    CGFloat rangeBottom = viewportBottom + buffer;

    NSInteger neededStart = NSNotFound;
    NSInteger neededEnd = NSNotFound;
    [self neededBubbleRangeForTop:rangeTop bottom:rangeBottom start:&neededStart end:&neededEnd];

    NSInteger expectedVisibleCount = 0;
    if (neededStart != NSNotFound && neededEnd != NSNotFound) {
        expectedVisibleCount = neededEnd - neededStart + 1;
    }

    if (_tiledRangeStart == neededStart &&
        _tiledRangeEnd == neededEnd &&
        (NSInteger)[_visibleBubbles count] == expectedVisibleCount) {
        return;
    }

    for (NSNumber *key in [_visibleBubbles allKeys]) {
        NSInteger index = [key integerValue];
        if (neededStart == NSNotFound || index < neededStart || index > neededEnd) {
            [self recycleBubble:[_visibleBubbles objectForKey:key]];
            [_visibleBubbles removeObjectForKey:key];
        }
    }

    if (neededStart != NSNotFound && neededEnd != NSNotFound) {
        for (NSInteger idx = neededStart; idx <= neededEnd; idx++) {
            NSNumber *key = @(idx);
            if ([_visibleBubbles objectForKey:key]) continue;

            NSDictionary *record = [_displayMessages objectAtIndex:(NSUInteger)idx];
            NSDictionary *layout = [_layoutCache objectAtIndex:(NSUInteger)idx];
            BubbleView *bubble = [self bubbleViewForRecord:record];
            CGRect f = bubble.frame;
            f.origin = CGPointMake(_margin, [[layout objectForKey:@"y"] floatValue]);
            bubble.frame = f;
            [_scrollView addSubview:bubble];
            [_visibleBubbles setObject:bubble forKey:key];
        }
    }

    _tiledRangeStart = neededStart;
    _tiledRangeEnd = neededEnd;
}

- (void)persistDisplayMessages
{
    BOOL didTrim = NO;
    while ([_displayMessages count] > kMaxDisplayMessages) {
        [_displayMessages removeObjectAtIndex:0];
        didTrim = YES;
    }
    if (didTrim) {
        [self rebuildLayoutsFromMessages];
    }
    [[NSUserDefaults standardUserDefaults] setObject:[_displayMessages copy] forKey:[self displayMessagesKey]];
}

- (void)scrollToBottom
{
    CGFloat visibleH = _scrollView.bounds.size.height;
    if (_scrollView.contentSize.height > visibleH) {
        CGPoint offset = CGPointMake(0, _scrollView.contentSize.height - visibleH);
        [_scrollView setContentOffset:offset animated:YES];
    }
}

#pragma mark - Send

- (void)sendTapped
{
    NSString *text = [_textField.text stringByTrimmingCharactersInSet:
                      [NSCharacterSet whitespaceAndNewlineCharacterSet]];
    if ([text length] == 0) return;
    if (_waitingForReply) return;

    [self addBubbleWithSender:@"You"
                         text:text
                         side:BubbleSideRight
                        color:UserBubbleColor()];

    _textField.text = @"";
    _waitingForReply = YES;
    _sendButton.alpha = 0.5;

    [self showTypingIndicator];
    [_chatService sendMessage:text];
}

#pragma mark - Typing Indicator

- (void)showTypingIndicator
{
    _typingBubble = [self bubbleViewWithSender:@"RelicClaw"
                                          time:@""
                                          text:@"..."
                                          side:BubbleSideLeft
                                         color:RelicBubbleColor()];
    CGRect f = _typingBubble.frame;
    f.origin = CGPointMake(_margin, _nextY);
    _typingBubble.frame = f;
    _typingBubble.alpha = 0.5;
    [_scrollView addSubview:_typingBubble];

    _scrollView.contentSize = CGSizeMake(self.view.bounds.size.width,
                                         _nextY + [_typingBubble totalHeight] + 24);
    [self scrollToBottom];
}

- (void)removeTypingIndicator
{
    if (_typingBubble) {
        [self recycleBubble:_typingBubble];
        _typingBubble = nil;
    }
}

#pragma mark - ChatServiceDelegate (Streaming)

- (void)chatServiceDidReceiveToken:(NSString *)fullTextSoFar
{
    _currentStreamText = [fullTextSoFar copy];

    if (!_streamingBubble) {
        [self removeTypingIndicator];
    }
    [self scheduleStreamingBubbleRefresh];
}

- (void)rebuildStreamingBubble
{
    NSString *text = _currentStreamText;
    if ([text length] == 0) text = @"...";

    if (!_streamingBubble) {
        _streamingBubble = [self bubbleViewWithSender:@"RelicClaw"
                                                 time:[self currentTimeString]
                                                 text:text
                                                 side:BubbleSideLeft
                                                color:RelicBubbleColor()];
        [_scrollView addSubview:_streamingBubble];
    } else {
        [_streamingBubble configureWithSender:@"RelicClaw"
                                         time:[self currentTimeString]
                                         text:text
                                         side:BubbleSideLeft
                                        color:RelicBubbleColor()
                                     maxWidth:_maxBubbleW];
    }
    CGRect f = _streamingBubble.frame;
    f.origin = CGPointMake(_margin, _nextY);
    _streamingBubble.frame = f;

    _scrollView.contentSize = CGSizeMake(self.view.bounds.size.width,
                                         _nextY + [_streamingBubble totalHeight] + 24);

    CGFloat visibleH = _scrollView.bounds.size.height;
    if (_scrollView.contentSize.height > visibleH) {
        [_scrollView setContentOffset:CGPointMake(0, _scrollView.contentSize.height - visibleH)
                             animated:NO];
    }
}

- (void)chatServiceDidFinishStreaming:(NSString *)finalText
{
    [self cancelStreamingBubbleRefresh];
    if (_streamingBubble) {
        [self recycleBubble:_streamingBubble];
        _streamingBubble = nil;
    }

    _waitingForReply = NO;
    _sendButton.alpha = 1.0;
    _currentStreamText = nil;

    if ([finalText length] > 0) {
        [self addBubbleWithSender:@"RelicClaw"
                             text:finalText
                             side:BubbleSideLeft
                            color:RelicBubbleColor()];
        [self requestAutoConversationTitleWithAssistantReply:finalText];
    }
}

- (void)chatServiceDidFailWithError:(NSString *)error
{
    [self cancelStreamingBubbleRefresh];
    [self removeTypingIndicator];
    if (_streamingBubble) {
        [self recycleBubble:_streamingBubble];
        _streamingBubble = nil;
    }

    _waitingForReply = NO;
    _sendButton.alpha = 1.0;
    _currentStreamText = nil;

    NSString *msg = [NSString stringWithFormat:@"\xE2\x9A\xA0 %@", error];
    [self addBubbleWithSender:@"RelicClaw"
                         text:msg
                         side:BubbleSideLeft
                        color:RelicBubbleColor()];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    self.navigationItem.title = @"";
}

- (BOOL)textFieldShouldReturn:(UITextField *)textField
{
    [self sendTapped];
    return NO;
}

#pragma mark - Keyboard

- (void)keyboardWillShow:(NSNotification *)note
{
    NSDictionary *info = [note userInfo];
    CGRect kbFrame = [[info objectForKey:UIKeyboardFrameEndUserInfoKey] CGRectValue];
    _keyboardH = kbFrame.size.height;
    double duration = [[info objectForKey:UIKeyboardAnimationDurationUserInfoKey] doubleValue];

    CGFloat navBarH = self.navigationController.navigationBar.frame.size.height + 20;
    CGFloat screenH = self.view.bounds.size.height;

    [UIView animateWithDuration:duration animations:^{
        _inputBar.frame = CGRectMake(0, screenH - _inputBarH - _keyboardH,
                                     self.view.bounds.size.width, _inputBarH);
        _scrollView.frame = CGRectMake(0, 0, self.view.bounds.size.width,
                                       screenH - _inputBarH - _keyboardH);
    } completion:^(BOOL finished) {
        [self scrollToBottom];
    }];
}

- (void)keyboardWillHide:(NSNotification *)note
{
    NSDictionary *info = [note userInfo];
    double duration = [[info objectForKey:UIKeyboardAnimationDurationUserInfoKey] doubleValue];
    _keyboardH = 0;

    CGFloat screenH = self.view.bounds.size.height;

    [UIView animateWithDuration:duration animations:^{
        _inputBar.frame = CGRectMake(0, screenH - _inputBarH,
                                     self.view.bounds.size.width, _inputBarH);
        _scrollView.frame = CGRectMake(0, 0, self.view.bounds.size.width,
                                       screenH - _inputBarH);
    }];
}

- (void)dismissKeyboard
{
    [_textField resignFirstResponder];
}

#pragma mark - UIScrollViewDelegate

- (void)scrollViewDidScroll:(UIScrollView *)scrollView
{
    [self tileVisibleBubbles];
}

- (void)scrollViewWillBeginDragging:(UIScrollView *)scrollView
{
    [self dismissKeyboard];
}

- (void)didReceiveMemoryWarning
{
    [super didReceiveMemoryWarning];
    for (NSNumber *key in [_visibleBubbles allKeys]) {
        BubbleView *bv = [_visibleBubbles objectForKey:key];
        [bv removeFromSuperview];
    }
    [_visibleBubbles removeAllObjects];
    [_bubbleReusePool removeAllObjects];
    [self invalidateTiledRange];
    [self tileVisibleBubbles];
}

- (void)dealloc
{
    [self cancelStreamingBubbleRefresh];
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

#pragma mark - Conversation helpers

- (NSString *)displayMessagesKey
{
    return [[ConversationStore sharedStore] displayMessagesKeyForConversationId:_conversationId];
}

- (void)reloadConversationTitle
{
    self.navigationItem.title = @"";
}

- (void)updateConversationPreviewWithText:(NSString *)text
{
    [[ConversationStore sharedStore] updatePreview:_conversationId text:text];
}

- (void)rebuildLayoutsFromMessages
{
    for (NSNumber *key in [_visibleBubbles allKeys]) {
        BubbleView *bubble = [_visibleBubbles objectForKey:key];
        [self recycleBubble:bubble];
    }
    [_visibleBubbles removeAllObjects];
    [_layoutCache removeAllObjects];
    [self invalidateTiledRange];

    _nextY = 10.0;
    for (NSDictionary *record in _displayMessages) {
        [self appendLayoutForRecord:record];
    }

    _scrollView.contentSize = CGSizeMake(self.view.bounds.size.width, _nextY + 10);
    [self tileVisibleBubbles];
}

- (BOOL)shouldAutoGenerateConversationTitle
{
    NSDictionary *conversation = [[ConversationStore sharedStore] conversationWithId:_conversationId];
    NSString *title = [conversation objectForKey:@"title"];
    if (![title isEqualToString:@"New Session"]) return NO;

    return ([_displayMessages count] == 3);
}

- (NSString *)firstUserMessageText
{
    for (NSDictionary *record in _displayMessages) {
        if ([[record objectForKey:@"side"] intValue] == BubbleSideRight) {
            return [record objectForKey:@"text"];
        }
    }
    return nil;
}

- (void)requestAutoConversationTitleWithAssistantReply:(NSString *)assistantReply
{
    if (![self shouldAutoGenerateConversationTitle]) return;

    NSString *userMessage = [self firstUserMessageText];
    if (![userMessage length] || ![assistantReply length]) return;

    [_chatService requestShortTitleForUserMessage:userMessage
                                   assistantReply:assistantReply
                                       completion:^(NSString *title) {
        if (![title length]) return;

        NSDictionary *conversation = [[ConversationStore sharedStore] conversationWithId:_conversationId];
        if (![[conversation objectForKey:@"title"] isEqualToString:@"New Session"]) return;

        [[ConversationStore sharedStore] renameConversation:_conversationId title:title];
    }];
}

#pragma mark - Bubble reuse

- (BubbleView *)bubbleViewWithSender:(NSString *)sender
                                time:(NSString *)time
                                text:(NSString *)text
                                side:(BubbleSide)side
                               color:(UIColor *)color
{
    BubbleView *bubble = [self dequeueReusableBubble];
    if (!bubble) {
        bubble = [BubbleView bubbleWithSender:sender
                                         time:time
                                         text:text
                                         side:side
                                        color:color
                                     maxWidth:_maxBubbleW];
    } else {
        [bubble configureWithSender:sender
                               time:time
                               text:text
                               side:side
                              color:color
                           maxWidth:_maxBubbleW];
    }
    return bubble;
}

- (BubbleView *)bubbleViewForRecord:(NSDictionary *)record
{
    BubbleSide side = (BubbleSide)[[record objectForKey:@"side"] intValue];
    UIColor *color = (side == BubbleSideRight) ? UserBubbleColor() : RelicBubbleColor();
    return [self bubbleViewWithSender:[record objectForKey:@"sender"]
                                 time:[record objectForKey:@"time"]
                                 text:[record objectForKey:@"text"]
                                 side:side
                                color:color];
}

- (BubbleView *)dequeueReusableBubble
{
    BubbleView *bubble = [_bubbleReusePool lastObject];
    if (!bubble) return nil;

    [_bubbleReusePool removeLastObject];
    bubble.alpha = 1.0;
    return bubble;
}

- (void)recycleBubble:(BubbleView *)bubble
{
    if (!bubble) return;

    bubble.alpha = 1.0;
    [bubble removeFromSuperview];
    [_bubbleReusePool addObject:bubble];
}

#pragma mark - Streaming refresh

- (void)scheduleStreamingBubbleRefresh
{
    if (_streamRefreshScheduled) return;

    _streamRefreshScheduled = YES;
    [self performSelector:@selector(flushStreamingBubbleRefresh)
               withObject:nil
               afterDelay:kStreamingRefreshInterval];
}

- (void)flushStreamingBubbleRefresh
{
    _streamRefreshScheduled = NO;
    [self rebuildStreamingBubble];
}

- (void)cancelStreamingBubbleRefresh
{
    _streamRefreshScheduled = NO;
    [NSObject cancelPreviousPerformRequestsWithTarget:self
                                             selector:@selector(flushStreamingBubbleRefresh)
                                               object:nil];
}

#pragma mark - Visible range

- (void)invalidateTiledRange
{
    _tiledRangeStart = NSNotFound;
    _tiledRangeEnd = NSNotFound;
}

- (void)neededBubbleRangeForTop:(CGFloat)rangeTop
                         bottom:(CGFloat)rangeBottom
                          start:(NSInteger *)start
                            end:(NSInteger *)end
{
    NSUInteger count = [_layoutCache count];
    if (count == 0) {
        if (start) *start = NSNotFound;
        if (end) *end = NSNotFound;
        return;
    }

    NSUInteger lo = 0;
    NSUInteger hi = count;
    while (lo < hi) {
        NSUInteger mid = (lo + hi) / 2;
        CGFloat y = [[[_layoutCache objectAtIndex:mid] objectForKey:@"y"] floatValue];
        CGFloat h = [[[_layoutCache objectAtIndex:mid] objectForKey:@"h"] floatValue];
        if ((y + h) < rangeTop) lo = mid + 1;
        else hi = mid;
    }

    if (lo >= count) {
        if (start) *start = NSNotFound;
        if (end) *end = NSNotFound;
        return;
    }

    CGFloat firstY = [[[_layoutCache objectAtIndex:lo] objectForKey:@"y"] floatValue];
    if (firstY > rangeBottom) {
        if (start) *start = NSNotFound;
        if (end) *end = NSNotFound;
        return;
    }

    NSUInteger last = lo;
    while ((last + 1) < count) {
        CGFloat nextY = [[[_layoutCache objectAtIndex:last + 1] objectForKey:@"y"] floatValue];
        if (nextY > rangeBottom) break;
        last++;
    }

    if (start) *start = (NSInteger)lo;
    if (end) *end = (NSInteger)last;
}

@end
