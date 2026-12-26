#!/usr/bin/env bash
# 兼容旧构建命令；预编译库和输入方案已随仓库分发。
exec bash "$(dirname "$0")/scripts/verify_build_inputs.sh"
