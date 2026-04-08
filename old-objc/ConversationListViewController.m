#import "ConversationListViewController.h"
#import <QuartzCore/QuartzCore.h>
#import "ConversationStore.h"
#import "ViewController.h"

static NSString *const kDefaultServerURL = @"http://192.168.31.13:18789";
static NSString *const kServerURLKey = @"RelicServerURL";
static NSInteger const kSettingsAlertTag = 100;
static NSInteger const kRenameAlertTag = 101;
static NSInteger const kConversationTitleTag = 201;
static NSInteger const kConversationPreviewTag = 202;
static NSInteger const kConversationTimeTag = 203;
static NSInteger const kConversationSeparatorTag = 204;

@implementation ConversationListViewController {
    UITableView    *_tableView;
    UILabel        *_emptyLabel;
    NSArray        *_conversations;
    NSString       *_pendingConversationId;
}

- (void)viewDidLoad
{
    [super viewDidLoad];

    self.title = @"RelicClaw";
    self.view.backgroundColor = [UIColor whiteColor];

    self.navigationItem.leftBarButtonItem = [[UIBarButtonItem alloc]
        initWithTitle:@"设置"
                style:UIBarButtonItemStylePlain
               target:self
               action:@selector(showSettings)];

    self.navigationItem.rightBarButtonItem = [[UIBarButtonItem alloc]
        initWithBarButtonSystemItem:UIBarButtonSystemItemAdd
                             target:self
                             action:@selector(createConversation)];

    _tableView = [[UITableView alloc] initWithFrame:self.view.bounds style:UITableViewStylePlain];
    _tableView.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _tableView.dataSource = self;
    _tableView.delegate = self;
    _tableView.rowHeight = 60.0;
    _tableView.separatorStyle = UITableViewCellSeparatorStyleNone;
    _tableView.tableFooterView = [[UIView alloc] initWithFrame:CGRectZero];
    [self.view addSubview:_tableView];

    _emptyLabel = [[UILabel alloc] initWithFrame:self.view.bounds];
    _emptyLabel.autoresizingMask = UIViewAutoresizingFlexibleWidth | UIViewAutoresizingFlexibleHeight;
    _emptyLabel.textAlignment = NSTextAlignmentCenter;
    _emptyLabel.textColor = [UIColor grayColor];
    _emptyLabel.font = [UIFont systemFontOfSize:15.0];
    _emptyLabel.numberOfLines = 0;
    _emptyLabel.text = @"还没有对话\n点右上角 + 新建";
    _tableView.backgroundView = _emptyLabel;

    UILongPressGestureRecognizer *longPress = [[UILongPressGestureRecognizer alloc]
        initWithTarget:self
                action:@selector(handleLongPress:)];
    longPress.minimumPressDuration = 0.5;
    longPress.delegate = self;
    [_tableView addGestureRecognizer:longPress];

    [self reloadConversations];
}

- (void)viewWillAppear:(BOOL)animated
{
    [super viewWillAppear:animated];
    [self reloadConversations];
}

#pragma mark - Data

- (void)reloadConversations
{
    _conversations = [[ConversationStore sharedStore] allConversations];
    [_tableView reloadData];
    _emptyLabel.hidden = ([_conversations count] > 0);
}

- (void)createConversation
{
    NSDictionary *conversation = [[ConversationStore sharedStore] createConversation];
    [self reloadConversations];

    ViewController *chatVC = [[ViewController alloc] initWithConversationId:[conversation objectForKey:@"id"]];
    [self.navigationController pushViewController:chatVC animated:YES];
}

- (void)deleteConversationWithId:(NSString *)conversationId
{
    if (![conversationId length]) return;

    [[ConversationStore sharedStore] deleteConversation:conversationId];
    _pendingConversationId = nil;
    [self reloadConversations];
}

- (NSString *)displayTimeStringForTimestamp:(NSNumber *)timestamp
{
    if (![timestamp isKindOfClass:[NSNumber class]]) return @"";

    NSDate *date = [NSDate dateWithTimeIntervalSince1970:[timestamp doubleValue]];
    NSDate *now = [NSDate date];
    NSTimeInterval delta = [now timeIntervalSinceDate:date];

    static NSDateFormatter *timeFormatter = nil;
    static NSDateFormatter *dateFormatter = nil;
    if (!timeFormatter) {
        timeFormatter = [[NSDateFormatter alloc] init];
        [timeFormatter setDateFormat:@"HH:mm"];
    }
    if (!dateFormatter) {
        dateFormatter = [[NSDateFormatter alloc] init];
        [dateFormatter setDateFormat:@"MM-dd"];
    }

    if (delta < 24 * 60 * 60) {
        return [timeFormatter stringFromDate:date];
    }
    return [dateFormatter stringFromDate:date];
}

#pragma mark - Actions

- (void)showSettings
{
    UIAlertView *alert = [[UIAlertView alloc] initWithTitle:@"⚙ 设置"
                                                    message:@"服务器地址"
                                                   delegate:self
                                          cancelButtonTitle:@"取消"
                                          otherButtonTitles:@"保存", nil];
    alert.alertViewStyle = UIAlertViewStylePlainTextInput;
    alert.tag = kSettingsAlertTag;

    UITextField *field = [alert textFieldAtIndex:0];
    NSString *savedURL = [[NSUserDefaults standardUserDefaults] stringForKey:kServerURLKey];
    field.text = savedURL ?: kDefaultServerURL;
    field.font = [UIFont systemFontOfSize:13.0];
    field.placeholder = @"http://192.168.x.x:18789";

    [alert show];
}

- (void)handleLongPress:(UILongPressGestureRecognizer *)gesture
{
    if (gesture.state != UIGestureRecognizerStateBegan) return;

    CGPoint point = [gesture locationInView:_tableView];
    NSIndexPath *indexPath = [_tableView indexPathForRowAtPoint:point];
    if (!indexPath) return;

    NSDictionary *conversation = [_conversations objectAtIndex:(NSUInteger)indexPath.row];
    _pendingConversationId = [conversation objectForKey:@"id"];

    UIActionSheet *sheet = [[UIActionSheet alloc] initWithTitle:[conversation objectForKey:@"title"]
                                                       delegate:self
                                              cancelButtonTitle:@"取消"
                                         destructiveButtonTitle:@"删除对话"
                                              otherButtonTitles:@"重命名", nil];
    [sheet showInView:self.view];
}

#pragma mark - UITableViewDataSource

- (NSInteger)tableView:(UITableView *)tableView numberOfRowsInSection:(NSInteger)section
{
    return (NSInteger)[_conversations count];
}

- (UITableViewCell *)tableView:(UITableView *)tableView cellForRowAtIndexPath:(NSIndexPath *)indexPath
{
    static NSString *const kCellId = @"ConversationCell";
    UITableViewCell *cell = [tableView dequeueReusableCellWithIdentifier:kCellId];
    if (!cell) {
        cell = [[UITableViewCell alloc] initWithStyle:UITableViewCellStyleDefault reuseIdentifier:kCellId];
        cell.backgroundColor = [UIColor whiteColor];
        cell.opaque = YES;
        cell.selectionStyle = UITableViewCellSelectionStyleBlue;

        UIView *backgroundView = [[UIView alloc] initWithFrame:CGRectZero];
        backgroundView.backgroundColor = [UIColor whiteColor];
        cell.backgroundView = backgroundView;

        UIView *selectedBG = [[UIView alloc] initWithFrame:CGRectZero];
        CAGradientLayer *selectedGrad = [CAGradientLayer layer];
        selectedGrad.colors = @[
            (id)[UIColor colorWithRed:0.24 green:0.53 blue:0.94 alpha:1.0].CGColor,
            (id)[UIColor colorWithRed:0.13 green:0.41 blue:0.86 alpha:1.0].CGColor
        ];
        selectedGrad.startPoint = CGPointMake(0.5, 0.0);
        selectedGrad.endPoint = CGPointMake(0.5, 1.0);
        selectedGrad.frame = CGRectMake(0, 0, tableView.bounds.size.width, tableView.rowHeight);
        [selectedBG.layer addSublayer:selectedGrad];

        UIView *selectedTopLine = [[UIView alloc] initWithFrame:CGRectMake(0, 0, tableView.bounds.size.width, 0.5)];
        selectedTopLine.backgroundColor = [UIColor colorWithWhite:1.0 alpha:0.30];
        [selectedBG addSubview:selectedTopLine];

        UIView *selectedBottomLine = [[UIView alloc] initWithFrame:CGRectMake(0, tableView.rowHeight - 0.5, tableView.bounds.size.width, 0.5)];
        selectedBottomLine.backgroundColor = [UIColor colorWithRed:0.08 green:0.27 blue:0.61 alpha:1.0];
        [selectedBG addSubview:selectedBottomLine];
        cell.selectedBackgroundView = selectedBG;

        UILabel *titleLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        titleLabel.tag = kConversationTitleTag;
        titleLabel.font = [UIFont boldSystemFontOfSize:15.0];
        titleLabel.textColor = [UIColor blackColor];
        titleLabel.backgroundColor = [UIColor clearColor];
        titleLabel.opaque = NO;
        titleLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [cell.contentView addSubview:titleLabel];

        UILabel *previewLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        previewLabel.tag = kConversationPreviewTag;
        previewLabel.font = [UIFont systemFontOfSize:12.0];
        previewLabel.textColor = [UIColor grayColor];
        previewLabel.backgroundColor = [UIColor clearColor];
        previewLabel.opaque = NO;
        previewLabel.lineBreakMode = NSLineBreakByTruncatingTail;
        [cell.contentView addSubview:previewLabel];

        UILabel *timeLabel = [[UILabel alloc] initWithFrame:CGRectZero];
        timeLabel.tag = kConversationTimeTag;
        timeLabel.font = [UIFont systemFontOfSize:11.0];
        timeLabel.textColor = [UIColor grayColor];
        timeLabel.textAlignment = NSTextAlignmentRight;
        timeLabel.backgroundColor = [UIColor clearColor];
        timeLabel.opaque = NO;
        [cell.contentView addSubview:timeLabel];

        UIView *separator = [[UIView alloc] initWithFrame:CGRectZero];
        separator.tag = kConversationSeparatorTag;
        separator.backgroundColor = [UIColor colorWithWhite:0.85 alpha:1.0];
        [cell.contentView addSubview:separator];
    }

    NSDictionary *conversation = [_conversations objectAtIndex:(NSUInteger)indexPath.row];
    NSString *preview = [conversation objectForKey:@"preview"];

    UILabel *titleLabel = (UILabel *)[cell.contentView viewWithTag:kConversationTitleTag];
    UILabel *previewLabel = (UILabel *)[cell.contentView viewWithTag:kConversationPreviewTag];
    UILabel *timeLabel = (UILabel *)[cell.contentView viewWithTag:kConversationTimeTag];
    UIView *separator = [cell.contentView viewWithTag:kConversationSeparatorTag];

    CGFloat contentWidth = tableView.bounds.size.width;
    CGFloat rowH = tableView.rowHeight;
    CGFloat leftPad = 14.0;
    CGFloat rightPad = 12.0;
    CGFloat timeWidth = 46.0;
    CGFloat separatorInset = 14.0;

    CGFloat titleH = 18.0;
    CGFloat previewH = 16.0;
    CGFloat innerGap = 4.0;
    CGFloat blockH = titleH + innerGap + previewH;
    CGFloat topPad = floorf((rowH - blockH) / 2.0);

    cell.backgroundView.frame = CGRectMake(0, 0, contentWidth, rowH);
    cell.selectedBackgroundView.frame = CGRectMake(0, 0, contentWidth, rowH);
    for (CALayer *layer in cell.selectedBackgroundView.layer.sublayers) {
        if ([layer isKindOfClass:[CAGradientLayer class]]) {
            layer.frame = cell.selectedBackgroundView.bounds;
        }
    }
    for (UIView *subview in cell.selectedBackgroundView.subviews) {
        if (subview.frame.origin.y < 1.0) {
            subview.frame = CGRectMake(0, 0, contentWidth, 0.5);
        } else {
            subview.frame = CGRectMake(0, rowH - 0.5, contentWidth, 0.5);
        }
    }

    titleLabel.frame = CGRectMake(leftPad, topPad, contentWidth - leftPad - rightPad - timeWidth - 6.0, titleH);
    previewLabel.frame = CGRectMake(leftPad, topPad + titleH + innerGap, contentWidth - leftPad - rightPad, previewH);
    timeLabel.frame = CGRectMake(contentWidth - rightPad - timeWidth, topPad + 1.0, timeWidth, 16.0);
    separator.frame = CGRectMake(separatorInset, rowH - 0.5, contentWidth - separatorInset, 0.5);

    titleLabel.text = [conversation objectForKey:@"title"];
    previewLabel.text = [preview length] > 0 ? preview : @"暂无消息";
    timeLabel.text = [self displayTimeStringForTimestamp:[conversation objectForKey:@"updatedAt"]];

    return cell;
}

- (BOOL)tableView:(UITableView *)tableView canEditRowAtIndexPath:(NSIndexPath *)indexPath
{
    return YES;
}

- (void)tableView:(UITableView *)tableView
commitEditingStyle:(UITableViewCellEditingStyle)editingStyle
forRowAtIndexPath:(NSIndexPath *)indexPath
{
    if (editingStyle != UITableViewCellEditingStyleDelete) return;

    NSDictionary *conversation = [_conversations objectAtIndex:(NSUInteger)indexPath.row];
    [self deleteConversationWithId:[conversation objectForKey:@"id"]];
}

#pragma mark - UITableViewDelegate

- (void)tableView:(UITableView *)tableView didSelectRowAtIndexPath:(NSIndexPath *)indexPath
{
    [tableView deselectRowAtIndexPath:indexPath animated:YES];

    NSDictionary *conversation = [_conversations objectAtIndex:(NSUInteger)indexPath.row];
    ViewController *chatVC = [[ViewController alloc] initWithConversationId:[conversation objectForKey:@"id"]];
    [self.navigationController pushViewController:chatVC animated:YES];
}

#pragma mark - UIAlertViewDelegate

- (void)alertView:(UIAlertView *)alertView clickedButtonAtIndex:(NSInteger)buttonIndex
{
    if (buttonIndex == alertView.cancelButtonIndex) {
        return;
    }

    if (alertView.tag == kSettingsAlertTag) {
        NSString *newURL = [[alertView textFieldAtIndex:0] text];
        NSString *trimmed = [newURL stringByTrimmingCharactersInSet:[NSCharacterSet whitespaceAndNewlineCharacterSet]];
        if ([trimmed length] > 0) {
            [[NSUserDefaults standardUserDefaults] setObject:trimmed forKey:kServerURLKey];
            [[NSUserDefaults standardUserDefaults] synchronize];
        }
        return;
    }

    if (alertView.tag == kRenameAlertTag) {
        NSString *newTitle = [[alertView textFieldAtIndex:0] text];
        [[ConversationStore sharedStore] renameConversation:_pendingConversationId title:newTitle];
        _pendingConversationId = nil;
        [self reloadConversations];
    }
}

#pragma mark - UIActionSheetDelegate

- (void)actionSheet:(UIActionSheet *)actionSheet clickedButtonAtIndex:(NSInteger)buttonIndex
{
    if (buttonIndex == actionSheet.cancelButtonIndex) {
        _pendingConversationId = nil;
        return;
    }

    if (buttonIndex == actionSheet.destructiveButtonIndex) {
        [self deleteConversationWithId:_pendingConversationId];
        return;
    }

    NSDictionary *conversation = [[ConversationStore sharedStore] conversationWithId:_pendingConversationId];
    if (!conversation) {
        _pendingConversationId = nil;
        return;
    }

    UIAlertView *alert = [[UIAlertView alloc] initWithTitle:@"重命名对话"
                                                    message:nil
                                                   delegate:self
                                          cancelButtonTitle:@"取消"
                                          otherButtonTitles:@"保存", nil];
    alert.alertViewStyle = UIAlertViewStylePlainTextInput;
    alert.tag = kRenameAlertTag;

    UITextField *field = [alert textFieldAtIndex:0];
    field.text = [conversation objectForKey:@"title"];
    field.font = [UIFont systemFontOfSize:13.0];
    [alert show];
}

@end
