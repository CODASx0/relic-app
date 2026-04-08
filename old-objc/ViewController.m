#import "ViewController.h"
#import "BubbleView.h"
#import "AquaSendButton.h"
#import "ChatService.h"

static NSString *const kDefaultServerURL  = @"http://192.168.31.13:18789";
static NSString *const kDefaultAuthToken  = @"0f44a14079075fb0e5b07869325d17a81649de533670f129";
static NSString *const kServerURLKey      = @"RelicServerURL";
static NSString *const kAuthTokenKey      = @"RelicAuthToken";
static NSString *const kDisplayMsgsKey    = @"RelicClaw_DisplayMessages";

static const NSInteger kMaxDisplayMessages = 200;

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

    /* View-recycling fields */
    NSMutableArray      *_layoutCache;     /* array of {y, height} dicts, 1:1 with _displayMessages */
    NSMutableDictionary *_visibleBubbles;  /* index (NSNumber) → BubbleView currently on-screen */
}

- (void)viewDidLoad
{
    [super viewDidLoad];

    self.title = @"RelicClaw";
    self.view.backgroundColor = [UIColor whiteColor];

    // Settings button in nav bar
    UIBarButtonItem *settingsBtn = [[UIBarButtonItem alloc]
        initWithTitle:@"\xE8\xAE\xBE\xE7\xBD\xAE"
                style:UIBarButtonItemStylePlain
               target:self
               action:@selector(showSettings)];
    self.navigationItem.rightBarButtonItem = settingsBtn;

    // Init ChatService
    NSString *savedURL   = [[NSUserDefaults standardUserDefaults] stringForKey:kServerURLKey];
    NSString *savedToken = [[NSUserDefaults standardUserDefaults] stringForKey:kAuthTokenKey];
    if (!savedURL)   savedURL   = kDefaultServerURL;
    if (!savedToken) savedToken = kDefaultAuthToken;
    _chatService = [[ChatService alloc] initWithServerURL:savedURL authToken:savedToken];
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
    _scrollView.backgroundColor = [UIColor whiteColor];
    _scrollView.alwaysBounceVertical = YES;
    _scrollView.delegate = self;
    [self.view addSubview:_scrollView];

    // Input bar
    _inputBar = [[UIView alloc] initWithFrame:CGRectMake(0, screenH - _inputBarH,
                                                          screenW, _inputBarH)];
    _inputBar.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleTopMargin;
    _inputBar.backgroundColor = [UIColor clearColor];

    // Gradient background: rgba(249,249,249,0.2) → rgba(240,240,240,0.2)
    CAGradientLayer *barGrad = [CAGradientLayer layer];
    barGrad.frame = _inputBar.bounds;
    barGrad.colors = @[
        (id)[UIColor colorWithRed:0.976 green:0.976 blue:0.976 alpha:0.2].CGColor,
        (id)[UIColor colorWithRed:0.941 green:0.941 blue:0.941 alpha:0.2].CGColor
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

    // Text field (no border, transparent bg)
    _textField = [[UITextField alloc] initWithFrame:CGRectMake(tfX, tfY, tfW, tfH)];
    _textField.borderStyle = UITextBorderStyleNone;
    _textField.font = [UIFont systemFontOfSize:13];
    _textField.placeholder = @"Message...";
    _textField.returnKeyType = UIReturnKeySend;
    _textField.delegate = self;
    _textField.autoresizingMask = UIViewAutoresizingFlexibleWidth;
    _textField.backgroundColor = [UIColor clearColor];
    _textField.contentVerticalAlignment = UIControlContentVerticalAlignmentCenter;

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

    // Restore saved messages or show greeting
    NSArray *saved = [[NSUserDefaults standardUserDefaults] arrayForKey:kDisplayMsgsKey];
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
    [self persistDisplayMessages];

    [self appendLayoutForRecord:record];
    _scrollView.contentSize = CGSizeMake(self.view.bounds.size.width, _nextY + 10);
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

    NSUInteger count = [_layoutCache count];
    NSMutableSet *needed = [NSMutableSet set];

    if (count > 0) {
        NSUInteger lo = 0, hi = count;
        while (lo < hi) {
            NSUInteger mid = (lo + hi) / 2;
            CGFloat y = [[[_layoutCache objectAtIndex:mid] objectForKey:@"y"] floatValue];
            CGFloat h = [[[_layoutCache objectAtIndex:mid] objectForKey:@"h"] floatValue];
            if ((y + h) < rangeTop) lo = mid + 1;
            else hi = mid;
        }
        for (NSUInteger i = lo; i < count; i++) {
            CGFloat y = [[[_layoutCache objectAtIndex:i] objectForKey:@"y"] floatValue];
            if (y > rangeBottom) break;
            [needed addObject:@(i)];
        }
    }

    /* Remove bubbles that scrolled out of range.
       Use actual frame bounds as safety net for tall bubbles whose
       cached height may diverge from the real rendered height. */
    for (NSNumber *key in [_visibleBubbles allKeys]) {
        if (![needed containsObject:key]) {
            BubbleView *bv = [_visibleBubbles objectForKey:key];
            CGFloat bvTop = bv.frame.origin.y;
            CGFloat bvBot = bvTop + bv.frame.size.height;
            if (bvBot < rangeTop || bvTop > rangeBottom) {
                [bv removeFromSuperview];
                [_visibleBubbles removeObjectForKey:key];
            }
        }
    }

    /* Create bubbles that just entered range */
    for (NSNumber *key in needed) {
        if ([_visibleBubbles objectForKey:key]) continue; /* already on screen */

        NSUInteger idx = [key unsignedIntegerValue];
        NSDictionary *record = [_displayMessages objectAtIndex:idx];
        NSDictionary *layout = [_layoutCache objectAtIndex:idx];
        BubbleSide side = (BubbleSide)[[record objectForKey:@"side"] intValue];
        UIColor *color = (side == BubbleSideRight) ? UserBubbleColor() : RelicBubbleColor();

        BubbleView *bubble = [BubbleView bubbleWithSender:[record objectForKey:@"sender"]
                                                     time:[record objectForKey:@"time"]
                                                     text:[record objectForKey:@"text"]
                                                     side:side
                                                    color:color
                                                 maxWidth:_maxBubbleW];
        CGRect f = bubble.frame;
        f.origin = CGPointMake(_margin, [[layout objectForKey:@"y"] floatValue]);
        bubble.frame = f;
        [_scrollView addSubview:bubble];
        [_visibleBubbles setObject:bubble forKey:key];
    }
}

- (void)persistDisplayMessages
{
    while ([_displayMessages count] > kMaxDisplayMessages) {
        [_displayMessages removeObjectAtIndex:0];
        if ([_layoutCache count] > 0) [_layoutCache removeObjectAtIndex:0];
    }
    [[NSUserDefaults standardUserDefaults] setObject:[_displayMessages copy] forKey:kDisplayMsgsKey];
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
    _typingBubble = [BubbleView bubbleWithSender:@"RelicClaw"
                                            time:@""
                                            text:@"..."
                                            side:BubbleSideLeft
                                           color:RelicBubbleColor()
                                        maxWidth:_maxBubbleW];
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
        [_typingBubble removeFromSuperview];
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
    [self rebuildStreamingBubble];
}

- (void)rebuildStreamingBubble
{
    if (_streamingBubble) {
        [_streamingBubble removeFromSuperview];
        _streamingBubble = nil;
    }

    NSString *text = _currentStreamText;
    if ([text length] == 0) text = @"...";

    _streamingBubble = [BubbleView bubbleWithSender:@"RelicClaw"
                                               time:[self currentTimeString]
                                               text:text
                                               side:BubbleSideLeft
                                              color:RelicBubbleColor()
                                           maxWidth:_maxBubbleW];
    CGRect f = _streamingBubble.frame;
    f.origin = CGPointMake(_margin, _nextY);
    _streamingBubble.frame = f;
    [_scrollView addSubview:_streamingBubble];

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
    if (_streamingBubble) {
        [_streamingBubble removeFromSuperview];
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
    }
}

- (void)chatServiceDidFailWithError:(NSString *)error
{
    [self removeTypingIndicator];
    if (_streamingBubble) {
        [_streamingBubble removeFromSuperview];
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

#pragma mark - Settings

- (void)showSettings
{
    UIAlertView *alert = [[UIAlertView alloc] initWithTitle:@"\xE2\x9A\x99 \xE8\xAE\xBE\xE7\xBD\xAE"
                                                    message:@"\xE6\x9C\x8D\xE5\x8A\xA1\xE5\x99\xA8\xE5\x9C\xB0\xE5\x9D\x80"
                                                   delegate:self
                                          cancelButtonTitle:@"\xE5\x8F\x96\xE6\xB6\x88"
                                          otherButtonTitles:@"\xE4\xBF\x9D\xE5\xAD\x98", @"\xE6\xB8\x85\xE9\x99\xA4\xE5\xAF\xB9\xE8\xAF\x9D", nil];
    alert.alertViewStyle = UIAlertViewStylePlainTextInput;
    UITextField *field = [alert textFieldAtIndex:0];
    field.text = _chatService.serverURL;
    field.font = [UIFont systemFontOfSize:13];
    field.placeholder = @"http://192.168.x.x:18789";
    alert.tag = 100;
    [alert show];
}

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex
{
    if (alertView.tag != 100) return;

    if (buttonIndex == 1) {
        NSString *newURL = [[alertView textFieldAtIndex:0] text];
        if ([newURL length] > 0) {
            _chatService.serverURL = newURL;
            [[NSUserDefaults standardUserDefaults] setObject:newURL forKey:kServerURLKey];
            [[NSUserDefaults standardUserDefaults] synchronize];
        }
    } else if (buttonIndex == 2) {
        [_chatService clearHistory];
        [_displayMessages removeAllObjects];
        [_layoutCache removeAllObjects];
        /* Remove all visible bubbles */
        for (NSNumber *key in [_visibleBubbles allKeys]) {
            [[_visibleBubbles objectForKey:key] removeFromSuperview];
        }
        [_visibleBubbles removeAllObjects];
        [self persistDisplayMessages];
        _nextY = 10.0;
        [self addBubbleWithSender:@"RelicClaw"
                             text:@"\xF0\x9F\x91\x8B Hello, world!"
                             side:BubbleSideLeft
                            color:RelicBubbleColor()];
    }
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
    [self tileVisibleBubbles];
}

- (void)dealloc
{
    [[NSNotificationCenter defaultCenter] removeObserver:self];
}

@end
