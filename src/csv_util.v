module main

import os
import encoding.csv
import strconv

pub fn load_csv_file(path string) ![][]string {
	content := os.read_file(path)!
	return parse_csv_text(content)
}

pub fn parse_csv_text(content string) ![][]string {
	mut reader := csv.new_reader(content)
	mut rows := [][]string{}
	for {
		row := reader.read() or { break }
		rows << row
	}
	if rows.len == 0 {
		rows << ['']
	}
	normalize_row_lengths(mut rows)
	return rows
}

pub fn save_csv_file(path string, rows [][]string) ! {
	mut writer := csv.new_writer(csv.WriterConfig{})
	for row in rows {
		writer.write(row)!
	}
	os.write_file(path, writer.str())!
}

pub fn normalize_row_lengths(mut rows [][]string) {
	mut max_cols := 0
	for row in rows {
		if row.len > max_cols {
			max_cols = row.len
		}
	}
	if max_cols == 0 {
		max_cols = 1
	}
	for mut row in rows {
		for row.len < max_cols {
			row << ''
		}
	}
}

fn cell_at(row []string, col int) string {
	if col >= 0 && col < row.len {
		return row[col]
	}
	return ''
}

// compare_cell_values 比较两格：能解析为数字则按数值比，否则按字符串比；空值排最前
fn compare_cell_values(a string, b string) int {
	ta := a.trim_space()
	tb := b.trim_space()
	if ta == '' && tb == '' {
		return 0
	}
	if ta == '' {
		return -1
	}
	if tb == '' {
		return 1
	}
	mut na := false
	mut nb := false
	mut va := f64(0)
	mut vb := f64(0)
	param := strconv.AtoF64Param{}
	if v := strconv.atof64(ta, param) {
		na = true
		va = v
	}
	if v := strconv.atof64(tb, param) {
		nb = true
		vb = v
	}
	if na && nb {
		if va < vb {
			return -1
		}
		if va > vb {
			return 1
		}
		return 0
	}
	if ta < tb {
		return -1
	}
	if ta > tb {
		return 1
	}
	return 0
}

// sort_rows_by_column 按列对整表行排序（行作为整体移动，不拆散列）
pub fn sort_rows_by_column(mut rows [][]string, col int, ascending bool) {
	if rows.len < 2 || col < 0 {
		return
	}
	normalize_row_lengths(mut rows)
	mut idx := []int{len: rows.len}
	for i in 0 .. rows.len {
		idx[i] = i
	}
	if ascending {
		idx.sort_with_compare(fn [col, rows] (a &int, b &int) int {
			return compare_cell_values(cell_at(rows[*a], col), cell_at(rows[*b], col))
		})
	} else {
		idx.sort_with_compare(fn [col, rows] (a &int, b &int) int {
			return -compare_cell_values(cell_at(rows[*a], col), cell_at(rows[*b], col))
		})
	}
	mut sorted := [][]string{len: rows.len}
	for i, j in idx {
		sorted[i] = rows[j]
	}
	rows.clear()
	for row in sorted {
		rows << row
	}
}

pub fn ensure_min_grid(mut rows [][]string, min_rows int, min_cols int) {
	if rows.len < min_rows {
		for _ in rows.len .. min_rows {
			rows << []string{len: min_cols}
		}
	}
	normalize_row_lengths(mut rows)
	if rows[0].len < min_cols {
		for mut row in rows {
			for row.len < min_cols {
				row << ''
			}
		}
	}
}
