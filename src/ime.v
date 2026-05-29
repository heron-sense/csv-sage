module main

import os
import sokol.sapp

const ime_buf_cap = 8192

pub fn ime_uses_native_text() bool {
	$if macos {
		return true
	}
	return false
}

fn ime_ensure_installed() {
	$if macos {
		if C.csv_editor_ime_is_installed() != 0 {
			return
		}
		win := sapp.macos_get_window()
		if win == unsafe { nil } {
			return
		}
		C.csv_editor_ime_init(win)
	}
}

pub fn ime_apply_pending(mut app &App) {
	$if macos {
		if !app.ime_focus_pending || app.sel_row < 0 {
			return
		}
		app.ime_focus_pending = false
		ime_begin_cell_edit(app.edit_text)
	}
}

pub fn ime_begin_cell_edit(text string) {
	$if macos {
		ime_ensure_installed()
		if C.csv_editor_ime_is_installed() == 0 {
			return
		}
		C.csv_editor_ime_set_text(text.str)
		C.csv_editor_ime_focus()
	}
}

pub fn ime_end_cell_edit() {
	$if macos {
		if C.csv_editor_ime_is_installed() == 0 {
			return
		}
		win := sapp.macos_get_window()
		if win == unsafe { nil } {
			return
		}
		C.csv_editor_ime_unfocus(win)
	}
}

pub fn ime_poll(mut app &App) {
	$if macos {
		if app.sel_row < 0 {
			return
		}
		mut buf := [ime_buf_cap]u8{}
		got := unsafe { C.csv_editor_ime_poll_text(&buf[0], ime_buf_cap) }
		if got != 0 {
			n := unsafe { C.strlen(&buf[0]) }
			new_text := unsafe { buf[..n].bytestr() }
			if new_text != app.edit_text {
				app.edit_text = new_text
				app.cursor_pos = rune_len(app.edit_text)
				app.sync_edit_to_row()
			}
		}
		match C.csv_editor_ime_poll_cmd() {
			1 {
				app.commit_edit()
				if app.sel_col + 1 < app.col_widths.len {
					app.select_cell(app.sel_row, app.sel_col + 1)
				} else if app.sel_row + 1 < app.rows.len {
					app.select_cell(app.sel_row + 1, 0)
				}
			}
			2 {
				app.commit_edit()
				if app.sel_row + 1 < app.rows.len {
					app.select_cell(app.sel_row + 1, app.sel_col)
				} else {
					app.add_row()
					app.select_cell(app.rows.len - 1, app.sel_col)
				}
			}
			else {}
		}
	}
}

pub fn macos_pasteboard_text() string {
	$if macos {
		res := os.execute('pbpaste')
		if res.exit_code == 0 {
			return res.output
		}
	}
	return ''
}

$if macos {
	#flag darwin -framework Cocoa
	#include "@VMODROOT/ime_macos.m"

	fn C.strlen(&char) usize
	fn C.csv_editor_ime_is_installed() int
	fn C.csv_editor_ime_init(win voidptr)
	fn C.csv_editor_ime_set_text(s &char)
	fn C.csv_editor_ime_focus()
	fn C.csv_editor_ime_unfocus(win voidptr)
	fn C.csv_editor_ime_poll_text(out &u8, cap int) int
	fn C.csv_editor_ime_poll_cmd() int
}
