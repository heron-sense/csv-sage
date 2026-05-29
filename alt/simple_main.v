import os

struct CSVTable {
mut:
	headers []string
	data    [][]string
}

fn main() {
	println('CSV Table Viewer - 控制台版本')
	println('=============================')
	
	mut csv_table := CSVTable{}
	
	for {
		println('\n选项:')
		println('1. 打开CSV文件')
		println('2. 显示表格')
		println('3. 显示统计信息')
		println('4. 导出为文本')
		println('5. 退出')
		
		print('请选择 (1-5): ')
		choice := os.get_line().trim_space()
		
		match choice {
			'1' {
				csv_table.open_csv_file()
			}
			'2' {
				csv_table.display_table()
			}
			'3' {
				csv_table.show_stats()
			}
			'4' {
				csv_table.export_to_text()
			}
			'5' {
				println('再见!')
				return
			}
			else {
				println('无效选择，请重试')
			}
		}
	}
}

fn (mut table CSVTable) open_csv_file() {
	print('请输入CSV文件路径 (或按回车使用示例文件): ')
	mut file_path := os.get_line().trim_space()
	
	if file_path == '' {
		file_path = 'assets/sample.csv'
		println('使用示例文件: ${file_path}')
	}
	
	if !os.exists(file_path) {
		println('错误: 文件不存在: ${file_path}')
		return
	}
	
	content := os.read_file(file_path) or {
		println('错误: 无法读取文件: ${err}')
		return
	}
	
	table.parse_csv_content(content)
	println('文件加载成功: ${file_path}')
}

fn (mut table CSVTable) parse_csv_content(content string) {
	lines := content.split_into_lines()
	
	if lines.len == 0 {
		table.headers = []string{}
		table.data = [][]string{}
		return
	}
	
	mut data := [][]string{}
	
	for line in lines {
		if line.trim_space() == '' {
			continue
		}
		
		// 简单的CSV解析
		fields := line.split(',')
		data << fields
	}
	
	// 设置数据
	table.data = data
	
	// 如果有数据，第一行作为表头
	if data.len > 0 {
		table.headers = data[0]
		table.data = data[1..] // 移除表头行
	} else {
		table.headers = []string{}
	}
}

fn (table CSVTable) display_table() {
	if table.data.len == 0 {
		println('没有数据可显示')
		return
	}
	
	println('\n表格内容:')
	println('================================================================================')
	
	// 显示表头
	if table.headers.len > 0 {
		for i, header in table.headers {
			print('${header:20}')
			if i < table.headers.len - 1 {
				print(' | ')
			}
		}
		println('')
		println('--------------------------------------------------------------------------------')
	}
	
	// 显示数据
	for row in table.data {
		for i, cell in row {
			print('${cell:20}')
			if i < row.len - 1 {
				print(' | ')
			}
		}
		println('')
	}
	
	println('================================================================================')
}

fn (table CSVTable) show_stats() {
	println('\n统计信息:')
	println('----------------------------------------')
	println('行数: ${table.data.len}')
	
	if table.data.len > 0 {
		println('列数: ${table.data[0].len}')
		
		// 显示表头信息
		if table.headers.len > 0 {
			println('\n表头:')
			for i, header in table.headers {
				println('  列 ${i + 1}: ${header}')
			}
		}
		
		// 显示前几行数据预览
		println('\n数据预览 (前5行):')
		for i := 0; i < table.data.len && i < 5; i++ {
			print('  行 ${i + 1}: ')
			for j, cell in table.data[i] {
				print('${cell}')
				if j < table.data[i].len - 1 {
					print(', ')
				}
			}
			println('')
		}
	} else {
		println('列数: 0')
	}
	
	println('----------------------------------------')
}

fn (table CSVTable) export_to_text() {
	if table.data.len == 0 {
		println('没有数据可导出')
		return
	}
	
	print('请输入保存路径 (默认: output.csv): ')
	mut save_path := os.get_line().trim_space()
	
	if save_path == '' {
		save_path = 'output.csv'
	}
	
	// 创建导出内容
	mut export_content := ''
	
	// 添加表头
	if table.headers.len > 0 {
		export_content += table.headers.join(',') + '\n'
	}
	
	// 添加数据行
	for row in table.data {
		export_content += row.join(',') + '\n'
	}
	
	os.write_file(save_path, export_content) or {
		println('错误: 保存失败: ${err}')
		return
	}
	
	println('文件已保存: ${save_path}')
}