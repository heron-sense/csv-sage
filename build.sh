#!/bin/sh
# macOS 中文输入法依赖 Cocoa 桥接，须用 -gc none 编译，否则可能崩溃。
set -e
cd "$(dirname "$0")"
v -gc none -o csv_editor .
echo "已生成 ./csv_editor（macOS 请运行此二进制以支持中文输入）"
