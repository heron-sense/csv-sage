module main

import os
import stbi
import sokol.sapp

const icon_size_count = 4
const icon_sizes = [32, 64, 128, 256]

// 滚动条滑块最小长度 = 2 个单元格高度（垂直/水平均适用）
pub fn scrollbar_min_thumb_len() f32 {
	return row_h * 2
}

@[heap]
struct IconImage {
mut:
	data   []u8
	width  int
	height int
}

@[heap]
pub struct IconBundle {
mut:
	images [icon_size_count]IconImage
	desc   sapp.IconDesc
}

// icon_path_from_config 解析图标路径：环境变量 > icon.conf > 默认 assets/icon.png
pub fn icon_path_from_config() string {
	env := os.getenv('CSV_EDITOR_ICON')
	if env != '' && os.is_file(env) {
		return env
	}
	for conf_path in ['assets/icon.conf', 'icon.conf'] {
		p := resolve_path(conf_path)
		if !os.is_file(p) {
			continue
		}
		content := os.read_file(p) or { continue }
		for line in content.split_into_lines() {
			mut s := line.trim_space()
			if s == '' || s.starts_with('#') {
				continue
			}
			if s.starts_with('icon_path=') {
				raw := s['icon_path='.len..].trim_space()
				if raw != '' {
					return resolve_path(raw)
				}
			}
		}
	}
	return resolve_path('assets/icon.png')
}

fn copy_pixels(img &stbi.Image) []u8 {
	n := img.width * img.height * img.nr_channels
	mut out := []u8{len: n}
	unsafe { vmemcpy(out.data, img.data, n) }
	return out
}

fn image_desc(img IconImage) sapp.ImageDesc {
	return sapp.ImageDesc{
		width:  img.width
		height: img.height
		pixels: sapp.Range{
			ptr:  img.data.data
			size: usize(img.data.len)
		}
	}
}

// load_app_icon 从 PNG 加载多尺寸图标供窗口/程序坞使用；失败返回 none
pub fn load_app_icon(path string) ?&IconBundle {
	if !os.is_file(path) {
		return none
	}
	src := stbi.load(path) or { return none }
	defer {
		src.free()
	}
	mut bundle := &IconBundle{}
	for i, sz in icon_sizes {
		if i >= icon_size_count {
			break
		}
		mut img := if src.width == sz && src.height == sz {
			IconImage{
				data:   copy_pixels(&src)
				width:  src.width
				height: src.height
			}
		} else {
			resized := stbi.resize_uint8(&src, sz, sz) or { continue }
			data := copy_pixels(&resized)
			resized.free()
			IconImage{
				data:   data
				width:  resized.width
				height: resized.height
			}
		}
		bundle.images[i] = img
	}
	bundle.desc = sapp.IconDesc{
		images: [
			image_desc(bundle.images[0]),
			image_desc(bundle.images[1]),
			image_desc(bundle.images[2]),
			image_desc(bundle.images[3]),
			sapp.ImageDesc{},
			sapp.ImageDesc{},
			sapp.ImageDesc{},
			sapp.ImageDesc{},
		]!
	}
	return bundle
}

// apply_app_icon 设置窗口标题栏 / 任务栏 / macOS 程序坞图标（需在应用启动后调用）
pub fn apply_app_icon(bundle &IconBundle) {
	sapp.set_icon(&bundle.desc)
}
