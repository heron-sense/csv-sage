module main

import math
import os
import time
import gg
import sokol.sapp

const toolbar_h = 44
const status_h = 24
const row_h = 28
const col_min_w = 96
const col_max_w = 640
const col_resize_grab = 5
const row_num_w = 48
const font_size = 16
const pad = 6
const cursor_blink_ms = 530
const cell_pad_x = 6
const scrollbar_w = f32(14)
const scrollbar_pad = f32(3)

struct TableLayout {
	top          f32
	viewport_w   f32
	viewport_h   f32
	content_w    f32
	content_h    f32
	show_v       bool
	show_h       bool
	max_scroll_x f32
	max_scroll_y f32
}

struct Btn {
	label string
	x     f32
	y     f32
	w     f32
	h     f32
}

struct CellVisible {
	text       string
	start_rune int
}

@[heap]
struct App {
mut:
	gg           &gg.Context = unsafe { nil }
	rows         [][]string
	file_path    string
	dirty        bool
	status       string
	scroll_x     f32
	scroll_y     f32
	sel_row      int = -1
	sel_col      int = -1
	edit_text    string
	cursor_pos  int
	col_widths   []f32
	buttons      []Btn
	last_click_t f64
	last_click_r int = -1
	last_click_c int = -1
	drag_v           bool
	drag_h           bool
	drag_v_grab      f32
	drag_h_grab      f32
	drag_col_resize  bool
	drag_col_idx     int = -1
	drag_col_start_x f32
	drag_col_start_w f32
	icon_bundle  &IconBundle = unsafe { nil }
	icon_applied bool
	sort_col          int = -1
	sort_asc          bool = true
	ime_focus_pending bool
}

fn main() {
	mut app := &App{
		rows: [['']]
		status: '就绪 — 点击单元格编辑，⌘O 打开，⌘S 保存'
	}
	app.recalc_col_widths()
	if os.args.len > 1 {
		path := resolve_path(os.args[1])
		if os.exists(path) {
			app.open_path(path) or {
				app.status = '无法打开: ${err}'
			}
		} else {
			app.status = '文件不存在: ${os.args[1]}'
		}
	}
	font_path := cjk_font_path()
	if font_path == '' {
		eprintln('警告: 未找到中文字体，可设置环境变量 CSV_EDITOR_FONT 指向 .ttf/.ttc')
	}
	mut win_icon := sapp.IconDesc{}
	if bundle := load_app_icon(icon_path_from_config()) {
		app.icon_bundle = bundle
		win_icon = bundle.desc
	} else {
		eprintln('提示: 未加载图标，可在 assets/icon.conf 或 CSV_EDITOR_ICON 中配置')
	}
	app.gg = gg.new_context(
		window_title: 'CSV 表格编辑器'
		width:        1100
		height:        720
		bg_color:     gg.Color{245, 245, 247, 255}
		font_path:    font_path
		icon:         win_icon
		resizable:  true
		resized_fn: on_resized
		user_data:    app
		init_fn:      on_init
		frame_fn:     frame
		click_fn:     click
		move_fn:      mouse_move
		unclick_fn:   mouse_up
		scroll_fn:    scroll
		keydown_fn:   key_down
		char_fn:      char_in
	)
	app.gg.run()
}

fn on_init(mut app App) {
	if app.icon_bundle != unsafe { nil } {
		apply_app_icon(app.icon_bundle)
		app.icon_applied = true
	}
}

fn frame(mut app App) {
	ime_apply_pending(mut app)
	ime_poll(mut app)
	// 部分平台在首帧再次设置，确保程序坞/任务栏图标生效
	if !app.icon_applied && app.icon_bundle != unsafe { nil } {
		apply_app_icon(app.icon_bundle)
		app.icon_applied = true
	}
	app.sync_viewport()
	app.gg.begin()
	app.layout_buttons(app.win_w())
	app.draw_ui()
	app.gg.end()
}

fn on_resized(_ &gg.Event, mut app App) {
	app.sync_viewport()
	app.gg.refresh_ui()
}

fn (mut app App) sync_viewport() {
	sz := app.gg.window_size()
	if sz.width != app.gg.width || sz.height != app.gg.height {
		app.gg.resize(sz.width, sz.height)
		app.clamp_scroll()
		app.drag_v = false
		app.drag_h = false
	}
}

fn (app &App) win_w() int {
	return app.gg.window_size().width
}

fn (app &App) win_h() int {
	return app.gg.window_size().height
}

fn (mut app App) layout_buttons(win_w int) {
	app.buttons = [
		Btn{label: '打开', x: 10, y: 8, w: 72, h: 28},
		Btn{label: '保存', x: 90, y: 8, w: 72, h: 28},
		Btn{label: '另存为', x: 170, y: 8, w: 88, h: 28},
		Btn{label: '+行', x: 270, y: 8, w: 56, h: 28},
		Btn{label: '+列', x: 334, y: 8, w: 56, h: 28},
	]
	_ = win_w
}

fn (mut app App) draw_ui() {
	ctx := app.gg
	win_w := app.win_w()
	win_h := app.win_h()
	// 工具栏
	ctx.draw_rect_filled(0, 0, f32(win_w), toolbar_h, gg.Color{230, 230, 235, 255})
	for btn in app.buttons {
		ctx.draw_rect_filled(btn.x, btn.y, btn.w, btn.h, gg.Color{70, 120, 220, 255})
		ctx.draw_rect_empty(btn.x, btn.y, btn.w, btn.h, gg.Color{40, 80, 160, 255})
		tw := ctx.text_width(btn.label)
		ctx.draw_text(int(btn.x + (btn.w - tw) / 2), int(btn.y + 6), btn.label,
			color: gg.white, size: font_size)
	}

	info := if app.file_path != '' {
		'${os.base(app.file_path)}${if app.dirty { ' *' } else { '' }}'
	} else {
		'未命名'
	}
	ctx.draw_text(410, 14, info, color: gg.Color{50, 50, 50, 255}, size: font_size)

	layout := app.table_layout()
	if layout.viewport_h < row_h {
		return
	}

	total_w := layout.content_w

	ctx.scissor_rect(0, int(layout.top), int(layout.viewport_w), int(layout.viewport_h))

	ox := -app.scroll_x
	oy := layout.top - app.scroll_y
	table_bottom := layout.top + layout.viewport_h

	ctx.draw_rect_filled(ox, oy, total_w, row_h, gg.Color{220, 225, 235, 255})
	ctx.draw_rect_filled(ox, oy, row_num_w, row_h, gg.Color{210, 215, 225, 255})
	ctx.draw_text(int(ox + 8), int(oy + pad), '#', color: gg.Color{80, 80, 90, 255},
		size: font_size)

	mut cx := ox + row_num_w
	for c, w in app.col_widths {
		if c == app.sort_col {
			ctx.draw_rect_filled(cx, oy, w, row_h, gg.Color{190, 210, 245, 255})
		}
		ctx.draw_rect_empty(cx, oy, w, row_h, gg.Color{190, 195, 205, 255})
		mut label := col_label(c)
		if c == app.sort_col {
			label += if app.sort_asc { ' ▲' } else { ' ▼' }
		}
		ctx.draw_text(int(cx + 8), int(oy + pad), label, color: gg.Color{80, 80, 90, 255},
			size: font_size)
		cx += w
	}

	for r, row in app.rows {
		ry := oy + row_h + f32(r) * row_h
		if ry + row_h < layout.top || ry > table_bottom {
			continue
		}
		bg := if r % 2 == 0 {
			gg.Color{255, 255, 255, 255}
		} else {
			gg.Color{248, 249, 252, 255}
		}
		ctx.draw_rect_filled(ox, ry, total_w, row_h, bg)
		ctx.draw_rect_filled(ox, ry, row_num_w, row_h, gg.Color{240, 242, 246, 255})
		ctx.draw_rect_empty(ox, ry, row_num_w, row_h, gg.Color{210, 215, 225, 255})
		ctx.draw_text(int(ox + 8), int(ry + pad), '${r + 1}',
			color: gg.Color{100, 100, 110, 255}, size: font_size)

		mut cell_x := ox + row_num_w
		for c, w in app.col_widths {
			text := if c < row.len { row[c] } else { '' }
			selected := app.sel_row == r && app.sel_col == c
			if selected {
				ctx.draw_rect_filled(cell_x, ry, w, row_h, gg.Color{200, 220, 255, 255})
			}
			ctx.draw_rect_empty(cell_x, ry, w, row_h, gg.Color{220, 225, 235, 255})
			display := if selected { app.edit_text } else { text }
			inner_w := cell_inner_w(w)
			text_x := int(cell_x + cell_pad_x)
			text_y := int(ry + pad)
			mut clipped := ''
			mut vis_start := 0
			if selected {
				vis := cell_visible_sliding(ctx, display, inner_w, app.cursor_pos, font_size)
				clipped = vis.text
				vis_start = vis.start_rune
			} else {
				clipped = clip_text_head(ctx, display, inner_w, font_size)
			}
			ctx.scissor_rect(int(cell_x), int(ry), int(w), int(row_h))
			ctx.draw_text(text_x, text_y, clipped, color: gg.Color{20, 20, 30, 255},
				size: font_size)
			if selected && app.cursor_blink_on() {
				mut local_pos := app.cursor_pos - vis_start
				if local_pos < 0 {
					local_pos = 0
				}
				max_local := rune_len(clipped)
				if local_pos > max_local {
					local_pos = max_local
				}
				prefix_in_vis := rune_str_before(clipped, local_pos)
				caret_left := cell_x + cell_pad_x
				caret_right := cell_x + w - cell_pad_x
				mut caret_x := caret_left + f32(measure_text(ctx, prefix_in_vis, font_size))
				if caret_x > caret_right {
					caret_x = caret_right
				}
				if caret_x < caret_left {
					caret_x = caret_left
				}
				ctx.draw_rect_filled(caret_x, ry + 5, 2, row_h - 10, gg.Color{30, 60, 200, 255})
			}
			ctx.scissor_rect(0, int(layout.top), int(layout.viewport_w), int(layout.viewport_h))
			cell_x += w
		}
	}

	ctx.scissor_rect(0, 0, win_w, win_h)

	app.draw_scrollbars(layout)

	ctx.draw_rect_filled(0, f32(win_h) - status_h, f32(win_w), status_h,
		gg.Color{235, 235, 240, 255})
	ctx.draw_text(8, win_h - int(status_h) + 4, app.status, color: gg.Color{60, 60, 70, 255},
		size: 14)
}

fn (mut app App) content_width() f32 {
	mut w := f32(row_num_w)
	for cw in app.col_widths {
		w += cw
	}
	return w
}

fn (mut app App) table_layout() TableLayout {
	app.ensure_col_widths_count()
	full_w := f32(app.win_w())
	full_h := f32(app.win_h()) - toolbar_h - status_h
	content_w := app.content_width()
	content_h := row_h + f32(app.rows.len) * row_h

	mut show_v := content_h > full_h
	mut show_h := content_w > full_w
	mut vw := full_w - if show_v { scrollbar_w } else { 0.0 }
	mut vh := full_h - if show_h { scrollbar_w } else { 0.0 }

	if content_h > vh {
		show_v = true
		vw = full_w - scrollbar_w
	}
	if content_w > vw {
		show_h = true
		vh = full_h - scrollbar_w
	}
	if show_v && show_h {
		vw = full_w - scrollbar_w
		vh = full_h - scrollbar_w
	}

	mut max_x := content_w - vw
	if max_x < 0 {
		max_x = 0
	}
	mut max_y := content_h - vh
	if max_y < 0 {
		max_y = 0
	}

	return TableLayout{
		top:          toolbar_h
		viewport_w:   vw
		viewport_h:   vh
		content_w:    content_w
		content_h:    content_h
		show_v:       show_v
		show_h:       show_h
		max_scroll_x: max_x
		max_scroll_y: max_y
	}
}

fn (mut app App) clamp_scroll() {
	layout := app.table_layout()
	if app.scroll_x < 0 {
		app.scroll_x = 0
	}
	if app.scroll_x > layout.max_scroll_x {
		app.scroll_x = layout.max_scroll_x
	}
	if app.scroll_y < 0 {
		app.scroll_y = 0
	}
	if app.scroll_y > layout.max_scroll_y {
		app.scroll_y = layout.max_scroll_y
	}
}

fn scrollbar_thumb_len(track_len f32, content_len f32, viewport_len f32) f32 {
	if content_len <= viewport_len {
		return track_len
	}
	mut thumb := track_len * viewport_len / content_len
	if thumb < scrollbar_min_thumb_len() {
		thumb = scrollbar_min_thumb_len()
	}
	if thumb > track_len {
		thumb = track_len
	}
	return thumb
}

fn (layout TableLayout) v_thumb_geom(scroll_y f32) (f32, f32, f32) {
	track_x := layout.viewport_w + scrollbar_pad
	track_y := layout.top
	track_h := layout.viewport_h
	thumb_h := scrollbar_thumb_len(track_h, layout.content_h, layout.viewport_h)
	if layout.max_scroll_y <= 0 {
		return track_x, track_y, thumb_h
	}
	ratio := scroll_y / layout.max_scroll_y
	thumb_y := track_y + ratio * (track_h - thumb_h)
	return track_x, thumb_y, thumb_h
}

fn (layout TableLayout) h_thumb_geom(scroll_x f32) (f32, f32, f32) {
	track_x := f32(0)
	track_y := layout.top + layout.viewport_h + scrollbar_pad
	track_w := layout.viewport_w
	thumb_w := scrollbar_thumb_len(track_w, layout.content_w, layout.viewport_w)
	if layout.max_scroll_x <= 0 {
		return track_x, track_y, thumb_w
	}
	ratio := scroll_x / layout.max_scroll_x
	thumb_x := track_x + ratio * (track_w - thumb_w)
	return thumb_x, track_y, thumb_w
}

fn (mut app App) draw_scrollbars(layout TableLayout) {
	ctx := app.gg
	track_bg := gg.Color{225, 227, 232, 255}
	thumb_bg := gg.Color{150, 156, 168, 255}
	thumb_drag := gg.Color{110, 118, 132, 255}
	border := gg.Color{200, 204, 212, 255}

	if layout.show_v {
		vx := layout.viewport_w
		ctx.draw_rect_filled(vx, layout.top, scrollbar_w, layout.viewport_h, track_bg)
		ctx.draw_rect_empty(vx, layout.top, scrollbar_w, layout.viewport_h, border)
		tx, thumb_y, thumb_h := layout.v_thumb_geom(app.scroll_y)
		thumb_w := scrollbar_w - scrollbar_pad * 2
		col := if app.drag_v { thumb_drag } else { thumb_bg }
		ctx.draw_rect_filled(tx, thumb_y, thumb_w, thumb_h, col)
	}

	if layout.show_h {
		hy := layout.top + layout.viewport_h
		ctx.draw_rect_filled(0, hy, layout.viewport_w, scrollbar_w, track_bg)
		ctx.draw_rect_empty(0, hy, layout.viewport_w, scrollbar_w, border)
		tx, ty, tw := layout.h_thumb_geom(app.scroll_x)
		thumb_h := scrollbar_w - scrollbar_pad * 2
		col := if app.drag_h { thumb_drag } else { thumb_bg }
		ctx.draw_rect_filled(tx, ty, tw, thumb_h, col)
	}

	if layout.show_v && layout.show_h {
		cx := layout.viewport_w
		cy := layout.top + layout.viewport_h
		ctx.draw_rect_filled(cx, cy, scrollbar_w, scrollbar_w, track_bg)
		ctx.draw_rect_empty(cx, cy, scrollbar_w, scrollbar_w, border)
	}
}

fn measure_text(ctx &gg.Context, s string, size int) int {
	if s == '' {
		return 0
	}
	ctx.set_text_cfg(gg.TextCfg{size: size})
	return ctx.text_width(s)
}

fn cell_inner_w(col_w f32) f32 {
	return col_w - cell_pad_x * 2
}

fn text_fits(ctx &gg.Context, s string, max_w f32, size int) bool {
	if s == '' {
		return true
	}
	return f32(measure_text(ctx, s, size)) <= max_w
}

fn (app &App) cursor_blink_on() bool {
	return (time.now().unix_milli() / cursor_blink_ms) % 2 == 0
}

fn rune_len(s string) int {
	return s.runes().len
}

fn rune_str_before(s string, pos int) string {
	rs := s.runes()
	if pos <= 0 {
		return ''
	}
	if pos >= rs.len {
		return s
	}
	mut out := []u8{}
	for i in 0 .. pos {
		out << rs[i].bytes()
	}
	return out.bytestr()
}

fn rune_str_after(s string, pos int) string {
	rs := s.runes()
	if pos >= rs.len {
		return ''
	}
	mut out := []u8{}
	for i in pos .. rs.len {
		out << rs[i].bytes()
	}
	return out.bytestr()
}

fn runes_slice(rs []rune, from int, to int) string {
	if from >= to || from >= rs.len {
		return ''
	}
	mut end := to
	if end > rs.len {
		end = rs.len
	}
	mut out := []u8{}
	for i in from .. end {
		out << rs[i].bytes()
	}
	return out.bytestr()
}

// cell_visible_sliding 以光标为右边界，取能放入宽度的最长片段（输入时窗口随末尾向后滑动）。
fn cell_visible_sliding(ctx &gg.Context, s string, max_w f32, cursor_rune int, size int) CellVisible {
	if s == '' {
		return CellVisible{text: '', start_rune: 0}
	}
	rs := s.runes()
	n := rs.len
	mut end := cursor_rune
	if end > n {
		end = n
	}
	if end == 0 {
		return CellVisible{text: '', start_rune: 0}
	}
	to_cursor := runes_slice(rs, 0, end)
	if text_fits(ctx, to_cursor, max_w, size) {
		return CellVisible{text: to_cursor, start_rune: 0}
	}
	mut start := 0
	for start < end {
		sub := runes_slice(rs, start, end)
		if text_fits(ctx, sub, max_w, size) {
			return CellVisible{text: sub, start_rune: start}
		}
		start++
	}
	return CellVisible{text: runes_slice(rs, end - 1, end), start_rune: end - 1}
}

// clip_text_head 未选中单元格宽度不足时展示开头，末尾以 … 表示省略。
fn clip_text_head(ctx &gg.Context, s string, max_w f32, size int) string {
	if s == '' {
		return ''
	}
	if text_fits(ctx, s, max_w, size) {
		return s
	}
	rs := s.runes()
	n := rs.len
	mut end := n
	for end > 0 {
		sub := runes_slice(rs, 0, end)
		suffix := if end < n { '…' } else { '' }
		if text_fits(ctx, sub + suffix, max_w, size) {
			return sub + suffix
		}
		end--
	}
	return s
}

// resolve_path 将命令行相对路径解析为可访问的绝对路径。
fn resolve_path(path string) string {
	if os.is_abs_path(path) {
		return path
	}
	if os.exists(path) {
		return os.real_path(path)
	}
	exe_dir := os.dir(os.executable())
	near_exe := os.join_path_single(exe_dir, path)
	if os.exists(near_exe) {
		return os.real_path(near_exe)
	}
	cwd := os.getwd()
	near_cwd := os.join_path_single(cwd, path)
	if os.exists(near_cwd) {
		return os.real_path(near_cwd)
	}
	return path
}

fn col_label(col int) string {
	if col < 26 {
		return [u8(65 + col)].bytestr()
	}
	return '${[u8(65 + col / 26 - 1)].bytestr()}${[u8(65 + col % 26)].bytestr()}'
}

fn (app &App) column_count() int {
	mut max_cols := 0
	for row in app.rows {
		if row.len > max_cols {
			max_cols = row.len
		}
	}
	if max_cols == 0 {
		return 1
	}
	return max_cols
}

// ensure_col_widths_count 仅保证列宽数组长度与列数一致（不根据内容改宽度）
fn (mut app App) ensure_col_widths_count() {
	n := app.column_count()
	for app.col_widths.len < n {
		app.col_widths << f32(col_min_w)
	}
}

// recalc_col_widths 根据全部单元格内容重新估算列宽（打开文件、新增列时调用，打字过程中不调用）
fn (mut app App) recalc_col_widths() {
	if app.rows.len == 0 {
		app.col_widths = [f32(col_min_w)]
		return
	}
	max_cols := app.column_count()
	app.col_widths = []f32{len: max_cols}
	for c in 0 .. max_cols {
		mut w := f32(col_min_w)
		for row in app.rows {
			if c < row.len {
				est := f32(row[c].len) * 8.5 + 16
				if est > w {
					w = est
				}
			}
		}
		if w > 320 {
			w = 320
		}
		app.col_widths[c] = w
	}
}

fn click(x f32, y f32, btn gg.MouseButton, mut app App) {
	if btn != .left {
		return
	}
	if y < toolbar_h {
		for i, b in app.buttons {
			if x >= b.x && x <= b.x + b.w && y >= b.y && y <= b.y + b.h {
				match i {
					0 { app.action_open() }
					1 { app.action_save() }
					2 { app.action_save_as() }
					3 { app.add_row() }
					4 { app.add_col() }
					else {}
				}
				return
			}
		}
		return
	}
	if y >= f32(app.win_h()) - status_h {
		return
	}
	layout := app.table_layout()
	if layout.show_v && x >= layout.viewport_w && x < layout.viewport_w + scrollbar_w && y >= layout.top && y < layout.top + layout.viewport_h {
		app.handle_v_scroll_click(y, layout)
		return
	}
	if layout.show_h && y >= layout.top + layout.viewport_h && y < layout.top + layout.viewport_h + scrollbar_w && x >= 0 && x < layout.viewport_w {
		app.handle_h_scroll_click(x, layout)
		return
	}
	if x >= layout.viewport_w || y >= layout.top + layout.viewport_h {
		return
	}
	if y >= layout.top && y < layout.top + layout.viewport_h {
		col := app.col_resize_column_at(x)
		if col >= 0 {
			app.commit_edit()
			app.drag_col_resize = true
			app.drag_col_idx = col
			app.drag_col_start_x = x
			app.drag_col_start_w = app.col_widths[col]
			return
		}
	}
	app.hit_cell(x, y, layout)
}

fn mouse_move(x f32, y f32, mut app App) {
	if app.drag_col_resize {
		app.apply_col_resize_drag(x)
		return
	}
	if !app.drag_v && !app.drag_h {
		return
	}
	layout := app.table_layout()
	if app.drag_v {
		_, thumb_y, thumb_h := layout.v_thumb_geom(app.scroll_y)
		track_h := layout.viewport_h
		if track_h > thumb_h {
			mut new_y := y - app.drag_v_grab
			if new_y < layout.top {
				new_y = layout.top
			}
			if new_y > layout.top + track_h - thumb_h {
				new_y = layout.top + track_h - thumb_h
			}
			ratio := (new_y - layout.top) / (track_h - thumb_h)
			app.scroll_y = ratio * layout.max_scroll_y
			app.clamp_scroll()
		}
		_ = thumb_y
	}
	if app.drag_h {
		thumb_x, _, thumb_w := layout.h_thumb_geom(app.scroll_x)
		track_w := layout.viewport_w
		if track_w > thumb_w {
			mut new_x := x - app.drag_h_grab
			if new_x < 0 {
				new_x = 0
			}
			if new_x > track_w - thumb_w {
				new_x = track_w - thumb_w
			}
			ratio := new_x / (track_w - thumb_w)
			app.scroll_x = ratio * layout.max_scroll_x
			app.clamp_scroll()
		}
		_ = thumb_x
	}
}

fn mouse_up(_x f32, _y f32, _btn gg.MouseButton, mut app App) {
	app.drag_v = false
	app.drag_h = false
	app.drag_col_resize = false
	app.drag_col_idx = -1
}

fn (mut app App) handle_v_scroll_click(y f32, layout TableLayout) {
	tx, thumb_y, thumb_h := layout.v_thumb_geom(app.scroll_y)
	thumb_w := scrollbar_w - scrollbar_pad * 2
	if y >= thumb_y && y <= thumb_y + thumb_h {
		app.drag_v = true
		app.drag_v_grab = y - thumb_y
		return
	}
	track_h := layout.viewport_h
	mut th := scrollbar_thumb_len(track_h, layout.content_h, layout.viewport_h)
	if track_h <= th {
		return
	}
	mut target := y - th / 2
	if target < layout.top {
		target = layout.top
	}
	if target > layout.top + track_h - th {
		target = layout.top + track_h - th
	}
	app.scroll_y = ((target - layout.top) / (track_h - th)) * layout.max_scroll_y
	app.clamp_scroll()
	_, _ = tx, thumb_w
}

fn (mut app App) handle_h_scroll_click(x f32, layout TableLayout) {
	thumb_x, ty, thumb_w := layout.h_thumb_geom(app.scroll_x)
	if x >= thumb_x && x <= thumb_x + thumb_w {
		app.drag_h = true
		app.drag_h_grab = x - thumb_x
		return
	}
	track_w := layout.viewport_w
	mut tw := scrollbar_thumb_len(track_w, layout.content_w, layout.viewport_w)
	if track_w <= tw {
		return
	}
	mut target := x - tw / 2
	if target < 0 {
		target = 0
	}
	if target > track_w - tw {
		target = track_w - tw
	}
	app.scroll_x = (target / (track_w - tw)) * layout.max_scroll_x
	app.clamp_scroll()
	_ = ty
}

fn scroll(e &gg.Event, mut app App) {
	app.scroll_y -= e.scroll_y * row_h * 3
	app.scroll_x -= e.scroll_x * 40
	app.clamp_scroll()
}

// col_resize_column_at 检测是否靠近某列右边界（用于拖动调整列宽）
fn (app &App) col_resize_column_at(x f32) int {
	ox := -app.scroll_x
	if x < ox + row_num_w {
		return -1
	}
	mut cx := ox + row_num_w
	for c, w in app.col_widths {
		edge := cx + w
		if math.abs(x - edge) <= col_resize_grab {
			return c
		}
		cx += w
	}
	return -1
}

fn (mut app App) apply_col_resize_drag(x f32) {
	if app.drag_col_idx < 0 || app.drag_col_idx >= app.col_widths.len {
		return
	}
	delta := x - app.drag_col_start_x
	mut nw := app.drag_col_start_w + delta
	if nw < f32(col_min_w) {
		nw = f32(col_min_w)
	}
	if nw > f32(col_max_w) {
		nw = f32(col_max_w)
	}
	app.col_widths[app.drag_col_idx] = nw
}

fn (mut app App) hit_column_header(x f32, ox f32) {
	if app.col_resize_column_at(x) >= 0 {
		return
	}
	if x < ox + row_num_w {
		return
	}
	mut cx := ox + row_num_w
	for c, w in app.col_widths {
		if x >= cx && x < cx + w {
			app.sort_by_column(c)
			return
		}
		cx += w
	}
}

fn (mut app App) sort_by_column(col int) {
	if app.rows.len < 2 {
		app.status = '数据不足，无法排序'
		return
	}
	app.commit_edit()
	if app.sort_col == col {
		app.sort_asc = !app.sort_asc
	} else {
		app.sort_col = col
		app.sort_asc = true
	}
	sort_rows_by_column(mut app.rows, col, app.sort_asc)
	app.dirty = true
	dir := if app.sort_asc { '升序' } else { '降序' }
	app.status = '已按列 ${col_label(col)} ${dir}排序（${app.rows.len} 行）'
	// 排序后保持选中该列第一行数据格
	if app.sel_row >= app.rows.len {
		app.sel_row = app.rows.len - 1
	}
	if app.sel_col != col {
		app.select_cell_at(app.sel_row, col, true)
	} else if app.sel_row >= 0 && app.sel_row < app.rows.len {
		app.edit_text = cell_at(app.rows[app.sel_row], col)
		app.cursor_pos = rune_len(app.edit_text)
	}
}

fn (mut app App) hit_cell(x f32, y f32, layout TableLayout) {
	ox := -app.scroll_x
	oy := layout.top - app.scroll_y

	if y < oy + row_h {
		app.hit_column_header(x, ox)
		return
	}
	ry := y - (oy + row_h)
	row := int(ry / row_h)
	if row < 0 || row >= app.rows.len {
		return
	}
	if x < ox + row_num_w {
		app.select_cell(row, 0)
		return
	}
	mut cx := ox + row_num_w
	for c, w in app.col_widths {
		if x >= cx && x < cx + w {
			now := f64(time.now().unix_milli())
			double_click := app.last_click_r == row && app.last_click_c == c && now - app.last_click_t < 400
			app.last_click_t = now
			app.last_click_r = row
			app.last_click_c = c
			app.select_cell(row, c)
			if double_click {
				app.status = '编辑: 行 ${row + 1} 列 ${col_label(c)}'
			}
			return
		}
		cx += w
	}
}

fn (mut app App) select_cell(row int, col int) {
	app.select_cell_at(row, col, true)
}

fn (mut app App) select_cell_at(row int, col int, cursor_at_end bool) {
	app.commit_edit()
	app.sel_row = row
	app.sel_col = col
	if row >= 0 && row < app.rows.len && col >= 0 {
		if col < app.rows[row].len {
			app.edit_text = app.rows[row][col]
		} else {
			app.edit_text = ''
		}
	}
	app.cursor_pos = if cursor_at_end { rune_len(app.edit_text) } else { 0 }
	app.ime_focus_pending = true
}

fn (mut app App) insert_at_cursor(text string) {
	if text == '' {
		return
	}
	before := rune_str_before(app.edit_text, app.cursor_pos)
	after := rune_str_after(app.edit_text, app.cursor_pos)
	app.edit_text = before + text + after
	app.cursor_pos += text.runes().len
	app.sync_edit_to_row()
}

fn (mut app App) commit_edit() {
	if app.sel_row < 0 || app.sel_col < 0 {
		return
	}
	ensure_min_grid(mut app.rows, app.sel_row + 1, app.sel_col + 1)
	old := app.rows[app.sel_row][app.sel_col]
	if old != app.edit_text {
		app.rows[app.sel_row][app.sel_col] = app.edit_text
		app.dirty = true
	}
}

fn key_down(code gg.KeyCode, mod gg.Modifier, mut app App) {
	cmd := mod == .super || mod == .ctrl

	if cmd {
		match code {
			.o { app.action_open() }
			.s { app.action_save() }
			.v {
				if app.sel_row >= 0 {
					app.insert_at_cursor(macos_pasteboard_text())
				}
			}
			else {}
		}
		return
	}

	match code {
		.enter, .kp_enter {
			app.commit_edit()
			if app.sel_row + 1 < app.rows.len {
				app.select_cell(app.sel_row + 1, app.sel_col)
			} else {
				app.add_row()
				app.select_cell(app.rows.len - 1, app.sel_col)
			}
		}
		.tab {
			app.commit_edit()
			if app.sel_col + 1 < app.col_widths.len {
				app.select_cell(app.sel_row, app.sel_col + 1)
			} else if app.sel_row + 1 < app.rows.len {
				app.select_cell(app.sel_row + 1, 0)
			}
		}
		.backspace {
			if app.cursor_pos > 0 {
				before := rune_str_before(app.edit_text, app.cursor_pos - 1)
				after := rune_str_after(app.edit_text, app.cursor_pos)
				app.edit_text = before + after
				app.cursor_pos--
				app.sync_edit_to_row()
			}
		}
		.delete {
			if app.cursor_pos < rune_len(app.edit_text) {
				before := rune_str_before(app.edit_text, app.cursor_pos)
				after := rune_str_after(app.edit_text, app.cursor_pos + 1)
				app.edit_text = before + after
				app.sync_edit_to_row()
			}
		}
		.home {
			app.cursor_pos = 0
		}
		.end {
			app.cursor_pos = rune_len(app.edit_text)
		}
		.up {
			if app.sel_row > 0 {
				app.commit_edit()
				app.select_cell(app.sel_row - 1, app.sel_col)
			}
		}
		.down {
			if app.sel_row + 1 < app.rows.len {
				app.commit_edit()
				app.select_cell(app.sel_row + 1, app.sel_col)
			}
		}
		.left {
			if app.cursor_pos > 0 {
				app.cursor_pos--
			} else if app.sel_col > 0 {
				app.commit_edit()
				app.select_cell(app.sel_row, app.sel_col - 1)
			}
		}
		.right {
			if app.cursor_pos < rune_len(app.edit_text) {
				app.cursor_pos++
			} else if app.sel_col + 1 < app.col_widths.len {
				app.commit_edit()
				app.select_cell_at(app.sel_row, app.sel_col + 1, false)
			}
		}
		else {}
	}
}

fn char_in(c u32, mut app App) {
	if ime_uses_native_text() {
		return
	}
	if app.sel_row < 0 {
		return
	}
	if c < 32 && c != 9 {
		return
	}
	ch := utf32_to_str(c)
	before := rune_str_before(app.edit_text, app.cursor_pos)
	after := rune_str_after(app.edit_text, app.cursor_pos)
	app.edit_text = before + ch + after
	app.cursor_pos += ch.runes().len
	app.sync_edit_to_row()
}

fn (mut app App) sync_edit_to_row() {
	if app.sel_row < 0 || app.sel_col < 0 {
		return
	}
	ensure_min_grid(mut app.rows, app.sel_row + 1, app.sel_col + 1)
	app.rows[app.sel_row][app.sel_col] = app.edit_text
	app.dirty = true
}

fn (mut app App) open_path(path string) ! {
	app.rows = load_csv_file(path)!
	app.recalc_col_widths()
	app.file_path = path
	app.dirty = false
	app.scroll_x = 0
	app.scroll_y = 0
	app.drag_v = false
	app.drag_h = false
	app.sort_col = -1
	app.sort_asc = true
	app.sel_row = 0
	app.sel_col = 0
	app.edit_text = if app.rows[0].len > 0 { app.rows[0][0] } else { '' }
	app.cursor_pos = rune_len(app.edit_text)
	app.status = '已打开: ${path}（${app.rows.len} 行 × ${app.rows[0].len} 列）'
	app.ime_focus_pending = true
}

fn (mut app App) action_open() {
	path := native_open_file()
	if path == '' {
		return
	}
	app.open_path(path) or {
		app.status = '打开失败: ${err}'
	}
}

fn (mut app App) action_save() {
	if app.file_path == '' {
		app.action_save_as()
		return
	}
	app.commit_edit()
	save_csv_file(app.file_path, app.rows) or {
		app.status = '保存失败: ${err}'
		return
	}
	app.dirty = false
	app.status = '已保存: ${app.file_path}'
}

fn (mut app App) action_save_as() {
	path := native_save_file()
	if path == '' {
		return
	}
	app.file_path = path
	app.action_save()
}

fn (mut app App) add_row() {
	app.commit_edit()
	mut new_row := []string{len: app.col_widths.len}
	app.rows << new_row
	app.dirty = true
	app.select_cell(app.rows.len - 1, 0)
	app.status = '已添加行'
}

fn (mut app App) add_col() {
	app.commit_edit()
	for mut row in app.rows {
		row << ''
	}
	app.col_widths << f32(col_min_w)
	app.dirty = true
	app.status = '已添加列'
}
