import net.http
import net.urllib
import os
import json

struct CSVData {
	headers []string
	rows    [][]string
}

fn main() {
	mut csv_data := CSVData{}
	
	println('CSV Table Viewer HTTP Server')
	println('============================')
	println('服务器运行在: http://localhost:8080')
	println('按 Ctrl+C 停止服务器')
	
	// 启动HTTP服务器
	http.new_server(port: 8080, handler: fn [mut csv_data] (mut req http.Request) http.Response {
		return handle_request(mut csv_data, req)
	}).listen_and_serve() or {
		eprintln('服务器启动失败: ${err}')
	}
}

fn handle_request(mut csv_data CSVData, req http.Request) http.Response {
	path := req.url.path
	
	match path {
		'/' {
			// 返回HTML页面
			html_content := os.read_file('assets/index.html') or {
				return http.Response{
					status: .not_found
					body: 'HTML文件未找到'
				}
			}
			
			return http.Response{
				status: .ok
				headers: {
					'Content-Type': 'text/html; charset=utf-8'
				}
				body: html_content
			}
		}
		'/upload' {
			if req.method != 'POST' {
				return http.Response{
					status: .method_not_allowed
					body: '只支持POST方法'
				}
			}
			
			// 解析multipart表单数据
			boundary := req.header.get('Content-Type') or { '' }.split('boundary=')[1] or {
				return http.Response{
					status: .bad_request
					body: '无效的Content-Type'
				}
			}
			
			parts := req.body.split('--${boundary}')
			mut file_content := ''
			
			for part in parts {
				if part.contains('filename=') {
					lines := part.split_into_lines()
					for i := 0; i < lines.len; i++ {
						if lines[i].contains('Content-Type:') {
							// 下一行开始是文件内容
							file_content = lines[i + 1..].join('\n').trim_space()
							break
						}
					}
					break
				}
			}
			
			if file_content == '' {
				return http.Response{
					status: .bad_request
					body: '未找到文件内容'
				}
			}
			
			// 解析CSV数据
			csv_data.parse_csv_content(file_content)
			
			return http.Response{
				status: .ok
				headers: {
					'Content-Type': 'application/json'
				}
				body: json.encode({
					'success': true
					'rows': csv_data.rows.len
					'cols': csv_data.headers.len
				})
			}
		}
		'/data' {
			// 返回CSV数据
			return http.Response{
				status: .ok
				headers: {
					'Content-Type': 'application/json'
				}
				body: json.encode({
					'headers': csv_data.headers
					'rows': csv_data.rows
				})
			}
		}
		else {
			// 尝试提供静态文件
			file_path := 'assets${path}'
			if os.exists(file_path) {
				content := os.read_file(file_path) or {
					return http.Response{
						status: .internal_server_error
						body: '读取文件失败'
					}
				}
				
				content_type := get_content_type(file_path)
				
				return http.Response{
					status: .ok
					headers: {
						'Content-Type': content_type
					}
					body: content
				}
			}
			
			return http.Response{
				status: .not_found
				body: '页面未找到: ${path}'
			}
		}
	}
}

fn (mut data CSVData) parse_csv_content(content string) {
	lines := content.split_into_lines()
	
	if lines.len == 0 {
		data.headers = []string{}
		data.rows = [][]string{}
		return
	}
	
	mut all_data := [][]string{}
	
	for line in lines {
		if line.trim_space() == '' {
			continue
		}
		
		// 简单的CSV解析
		fields := line.split(',')
		all_data << fields
	}
	
	// 设置数据
	if all_data.len > 0 {
		data.headers = all_data[0]
		data.rows = all_data[1..] // 移除表头行
	} else {
		data.headers = []string{}
		data.rows = [][]string{}
	}
}

fn get_content_type(file_path string) string {
	if file_path.ends_with('.html') {
		return 'text/html; charset=utf-8'
	} else if file_path.ends_with('.css') {
		return 'text/css'
	} else if file_path.ends_with('.js') {
		return 'application/javascript'
	} else if file_path.ends_with('.png') {
		return 'image/png'
	} else if file_path.ends_with('.jpg') || file_path.ends_with('.jpeg') {
		return 'image/jpeg'
	} else if file_path.ends_with('.csv') {
		return 'text/csv'
	} else if file_path.ends_with('.txt') {
		return 'text/plain'
	}
	
	return 'application/octet-stream'
}