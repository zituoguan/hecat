SHELL := /bin/bash

.PHONY: help # 生成带描述的目标列表
help:
	@echo "用法: make 目标"
	@echo "可用目标:"
	@grep '^.PHONY: .* #' Makefile | sed 's/\.PHONY: \(.*\) # \(.*\)/\1	\2/' | expand -t20

.PHONY: clean # 清理由 make install/test_run 生成的文件
clean:
	-rm -rf build/ dist/ hecat.egg-info/ $(shell find . -type d -name __pycache__ -not -path './.venv/*') tests/awesome-selfhosted tests/awesome-selfhosted-data tests/audio/ tests/video/ tests/shaarli.yml tests/html-table hecat.log tests/awesome-selfhosted-html tests/requirements.txt trivy trivy_*_Linux-64bit.tar.gz tests/webpages/ tests/webpages-visibility/

.PHONY: venv # 创建虚拟环境
venv:
	python3 -m venv .venv

# 不要从 setup.py/install_requires 安装 sphinx，这是针对 https://github.com/sphinx-doc/sphinx/issues/11130 的临时解决方案
.PHONY: install # 安装在虚拟环境中
install: venv
	.venv/bin/pip3 install wheel && \
	.venv/bin/python3 -m pip install .

##### 测试 #####

.PHONY: test # run all tests
test: test_short test_long

.PHONY: test_short # run tests except those that consume github API requests/long URL checks
test_short: test_pylint clean test_import_shaarli test_archive_webpages test_visibility_move test_download_video test_download_audio test_export_html_table \
    clone_awesome_selfhosted test_download_icons test_export_awesome_selfhosted_md test_awesome_lint \
    test_export_awesome_selfhosted_html

.PHONY: test_long # run long tests
test_long: test_process_awesome_selfhosted

.PHONY: test_pylint # run linter (non blocking)
test_pylint: install
	.venv/bin/pip3 install pylint pyyaml
	.venv/bin/pylint --fail-on E,W --fail-under=9.82 --disable=too-many-locals,line-too-long,consider-using-f-string,no-else-return hecat

.PHONY: clone_awesome_selfhosted # 克隆 awesome-selfhosted/awesome-selfhosted-data
clone_awesome_selfhosted:
	git clone --depth=1 https://github.com/awesome-selfhosted/awesome-selfhosted tests/awesome-selfhosted
	git clone https://github.com/awesome-selfhosted/awesome-selfhosted-data tests/awesome-selfhosted-data

.PHONY: test_import_awesome_selfhosted # 测试从 awesome-sefhosted 导入
test_import_awesome_selfhosted: install
	rm -rf tests/awesome-selfhosted-data/{tags,software,platforms}
	mkdir tests/awesome-selfhosted-data/{tags,software,platforms}
	.venv/bin/hecat --config tests/.hecat.import_awesome_selfhosted.yml && \
	.venv/bin/hecat --config tests/.hecat.import_awesome_selfhosted_nonfree.yml

.PHONY: test_process_awesome_selfhosted # test all processing steps on awesome-selfhosted-data
test_process_awesome_selfhosted: install test_url_check test_update_software_metadata test_download_icons test_awesome_lint
	cd tests/awesome-selfhosted-data && git --no-pager diff --color=always

.PHONY: test_url_check # 在 awesome-sefhosted-data 上测试 URL 检查器
test_url_check: install
	.venv/bin/hecat --config tests/.hecat.url_check.yml

.PHONY: test_update_software_metadata # test software metadata updater/processor on awesome-selfhosted-data
test_update_software_metadata: install
	.venv/bin/hecat --log-level DEBUG --config tests/.hecat.update_metadata.yml

.PHONY: test_awesome_lint # 在 awesome-sefhosted-data 上测试 linter/合规性检查器
test_awesome_lint: install
	.venv/bin/hecat --config tests/.hecat.awesome_lint.yml

.PHONY: test_download_icons # test icon downloader processor on awesome-selfhosted-data
test_download_icons: install
	.venv/bin/hecat --config tests/.hecat.download_icons.yml

.PHONY: test_export_awesome_selfhosted_md # 测试从 awesome-selfhosted-data 导出到单页 markdown
test_export_awesome_selfhosted_md: install
	.venv/bin/hecat --config tests/.hecat.export_markdown_singlepage.yml && \
	cd tests/awesome-selfhosted && git --no-pager diff --color=always

.PHONY: test_export_awesome_selfhosted_html # 测试从 awesome-selfhosted-data 导出到单页 HTML
test_export_awesome_selfhosted_html: install
	rm -rf tests/awesome-selfhosted-html
	mkdir -p tests/awesome-selfhosted-html
	.venv/bin/hecat --config tests/.hecat.export_markdown_multipage.yml && \
	sed -i 's|<a href="https://github.com/pradyunsg/furo">Furo</a>|<a href="https://github.com/nodiscc/hecat/">hecat</a>, <a href="https://www.sphinx-doc.org/">sphinx</a> and <a href="https://github.com/pradyunsg/furo">furo</a>. Content under <a href="https://github.com/awesome-selfhosted/awesome-selfhosted-data/blob/master/LICENSE">CC-BY-SA 3.0</a> license.|' .venv/lib/python*/site-packages/furo/theme/furo/page.html && \
	.venv/bin/sphinx-build -b html -c tests/ -d tests/awesome-selfhosted-html/.doctrees tests/awesome-selfhosted-html/md/ tests/awesome-selfhosted-html/html/
	# 移除用于静态站点发布的未使用文件
	rm tests/awesome-selfhosted-html/html/.buildinfo tests/awesome-selfhosted-html/html/objects.inv

.PHONY: test_import_shaarli # 测试从 shaarli JSON 导入
test_import_shaarli: install
	.venv/bin/hecat --config tests/.hecat.import_shaarli.yml

.PHONY: test_download_video # 测试从 shaarli 导入下载视频，测试日志文件创建
test_download_video: install
	rm -f tests/hecat.log
	.venv/bin/hecat --log-file tests/hecat.log --config tests/.hecat.download_video.yml
	grep -q 'writing data file tests/shaarli.yml' tests/hecat.log

.PHONY: test_download_audio # 测试从 shaarli 导入下载音频文件
test_download_audio: install
	.venv/bin/hecat --config tests/.hecat.download_audio.yml

.PHONY: test_archive_webpages # 测试网页归档
test_archive_webpages: install
	mkdir -p tests/webpages
	# 创建应该被 clean_removed 移除的目录
	mkdir -p tests/webpages/public/9999999999
	.venv/bin/hecat --log-level DEBUG --config tests/.hecat.archive_webpages.yml
	# test existence and content of archived page
	@grep -q 'official Debian installation media can be purchased' tests/webpages/public/232/www.debian.org/releases/stable/amd64/ch01s05.en.html
	# test that directories were effectively removed
	@if [[ -d tests/webpages/public/9999999999 ]]; then echo "ERROR tests/webpages/public/9999999999 should have been removed by clean_removed: True"; exit 1; fi
	@if [[ -d tests/webpages/public/6625 ]]; then echo "ERROR tests/webpages/public/6625 should have been removed by clean_excluded: True"; exit 1; fi


.PHONY: test_visibility_move # 测试条目可见性变化时移动归档目录（无需网络）
test_visibility_move: install
	rm -rf tests/webpages-visibility
	mkdir -p tests/webpages-visibility/public/4242
	touch tests/webpages-visibility/public/4242/index.html
	.venv/bin/hecat --log-file tests/hecat.log --config tests/.hecat.visibility_move.yml
	@grep -q 'changed visibility: moving archive' tests/hecat.log || { echo "ERROR: expected visibility move log message not found"; exit 1; }
	@if [[ ! -d tests/webpages-visibility/private/4242 ]]; then echo "ERROR tests/webpages-visibility/private/4242 should exist after the move"; exit 1; fi
	@if [[ -d tests/webpages-visibility/public/4242 ]]; then echo "ERROR tests/webpages-visibility/public/4242 should have been moved"; exit 1; fi

.PHONY: test_export_html_table # 测试将 shaarli 数据导出为 HTML 表格
test_export_html_table: install
	mkdir -p tests/html-table
	.venv/bin/hecat --config tests/.hecat.export_html_table.yml

UPDATECLI_VERSION = 0.125.0

.PHONY: install_updatecli # install updatecli binary
install_updatecli:
	wget -q --continue https://github.com/updatecli/updatecli/releases/download/v$(UPDATECLI_VERSION)/updatecli_Linux_x86_64.tar.gz
	tar -xzf updatecli_Linux_x86_64.tar.gz updatecli
	rm updatecli_Linux_x86_64.tar.gz

.PHONY: test_updatecli # run updatecli in apply mode (creates PRs)
test_updatecli: install_updatecli
	./updatecli pipeline apply --config .updatecli.d/ --clean-git-branches=true

TRIVY_VERSION=0.44.0
TRIVY_EXIT_CODE=1
.PHONY: scan_trivy # 运行 trivy 漏洞扫描器
scan_trivy:
	.venv/bin/pip3 freeze --local > tests/requirements.txt
	wget --quiet --continue -O trivy_$(TRIVY_VERSION)_Linux-64bit.tar.gz https://github.com/aquasecurity/trivy/releases/download/v$(TRIVY_VERSION)/trivy_$(TRIVY_VERSION)_Linux-64bit.tar.gz
	tar -z -x trivy -f trivy_$(TRIVY_VERSION)_Linux-64bit.tar.gz
	./trivy --exit-code $(TRIVY_EXIT_CODE) fs tests/requirements.txt
	