// ime_macos.m — 隐藏 NSTextView 承接系统输入法；文本经队列由 V 主循环读取（不从 ObjC 回调 V）。
#import <Cocoa/Cocoa.h>
#include <stdbool.h>
#include <string.h>

enum {
	CSV_IME_CMD_NONE = 0,
	CSV_IME_CMD_TAB = 1,
	CSV_IME_CMD_ENTER = 2,
};

static NSTextView *g_tv = nil;
static id g_delegate = nil;
static bool g_syncing = false;
static bool g_installed = false;

static char g_pending_text[8192];
static bool g_has_text = false;
static int g_pending_cmd = CSV_IME_CMD_NONE;

static void ime_queue_text(const char *utf8) {
	if (!utf8) {
		utf8 = "";
	}
	strncpy(g_pending_text, utf8, sizeof(g_pending_text) - 1);
	g_pending_text[sizeof(g_pending_text) - 1] = '\0';
	g_has_text = true;
}

static void ime_queue_cmd(int cmd) {
	g_pending_cmd = cmd;
}

int csv_editor_ime_is_installed(void) {
	return g_installed ? 1 : 0;
}

int csv_editor_ime_poll_text(char *out, int cap) {
	if (!g_has_text || !out || cap <= 0) {
		return 0;
	}
	strncpy(out, g_pending_text, (size_t)cap - 1);
	out[cap - 1] = '\0';
	g_has_text = false;
	return 1;
}

int csv_editor_ime_poll_cmd(void) {
	int cmd = g_pending_cmd;
	g_pending_cmd = CSV_IME_CMD_NONE;
	return cmd;
}

@interface CSVImeDelegate : NSObject <NSTextViewDelegate>
@end

@implementation CSVImeDelegate
- (void)textDidChange:(NSNotification *)note {
	if (g_syncing) {
		return;
	}
	NSTextView *tv = note.object;
	if (![tv isKindOfClass:[NSTextView class]]) {
		return;
	}
	const char *utf8 = tv.string.UTF8String;
	if (utf8) {
		ime_queue_text(utf8);
	}
}

- (BOOL)textView:(NSTextView *)textView doCommandBySelector:(SEL)commandSelector {
	(void)textView;
	if (commandSelector == @selector(insertTab:)) {
		ime_queue_cmd(CSV_IME_CMD_TAB);
		return YES;
	}
	if (commandSelector == @selector(insertNewline:)) {
		ime_queue_cmd(CSV_IME_CMD_ENTER);
		return YES;
	}
	return NO;
}
@end

void csv_editor_ime_init(void *win_ptr) {
	if (g_tv) {
		return;
	}
	NSWindow *win = (__bridge NSWindow *)win_ptr;
	NSView *cv = win.contentView;

	NSScrollView *scroll = [[NSScrollView alloc] initWithFrame:NSMakeRect(-200, -200, 4, 4)];
	scroll.hasVerticalScroller = NO;
	scroll.hasHorizontalScroller = NO;
	scroll.borderType = NSNoBorder;
	scroll.drawsBackground = NO;

	g_tv = [[NSTextView alloc] initWithFrame:NSMakeRect(0, 0, 4, 4)];
	g_tv.font = [NSFont systemFontOfSize:16];
	g_tv.backgroundColor = [NSColor clearColor];
	g_tv.drawsBackground = NO;
	g_tv.textContainerInset = NSMakeSize(0, 0);
	scroll.documentView = g_tv;

	g_delegate = [CSVImeDelegate new];
	g_tv.delegate = g_delegate;

	[cv addSubview:scroll];
	g_installed = true;
}

void csv_editor_ime_set_text(const char *utf8) {
	if (!g_tv) {
		return;
	}
	if (!utf8) {
		utf8 = "";
	}
	NSString *s = [NSString stringWithUTF8String:utf8];
	if (!s) {
		s = @"";
	}
	g_syncing = true;
	g_tv.string = s;
	g_syncing = false;
	g_has_text = false;
}

void csv_editor_ime_focus(void) {
	if (!g_tv || !g_tv.window) {
		return;
	}
	[g_tv.window makeFirstResponder:g_tv];
}

void csv_editor_ime_unfocus(void *win_ptr) {
	if (!g_tv) {
		return;
	}
	NSWindow *win = (__bridge NSWindow *)win_ptr;
	[win makeFirstResponder:win.contentView];
}
