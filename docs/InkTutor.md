# InkTutor 本机队列

如果希望由自己的辅导程序决定什么时候提醒，可以在 **AI** 设置里选「仅本机」。订阅和 API Key 直接接入时无需运行这里的脚本。脚本本身只在本机读写，不会自行启动模型。

在仓库根目录运行以下命令，先完成一次 `make setup`。

```sh
export PYTHONPATH="$PWD/.build/py"
cd apps/InkTutor
python3.13 bridge.py check 5
```

`check` 等待最多 5 秒，输出 JSON 数组并更新在线状态。首次使用可打开 InkTeX 草稿本写几行，在小窗点「看一眼」，再执行一次。手动查看请求包含 `type=look` 和 `id`，对应的图片在 `~/Library/Application Support/InkSuite/Tutor/reviews/<id>.png`。

## 回复一条请求

将示例 ID 换成实际返回值。对每次手动查看单独回复，即使建议继续也给出确认。

```sh
python3.13 bridge.py ok look-1700000000000-ABCDEF01
```

上面的命令会回复「看过了，继续。」。要发具体的提示，可以用下面的命令代替它，正文从标准输入读取。文字提问同样使用 `send`，最后一个参数换成文字请求的 ID。

```sh
printf '%s' '再看一下内层函数的导数。' | python3.13 bridge.py send '链式法则' look-1700000000000-ABCDEF01
```

回复成功后，对应查看图会移除，已答文字问题会改为 `.answered` 文件。最近 24 条回复保存在 `notes.json`。历史和待处理文件都可能包含个人信息，请勿提交。

## 可选的停笔观察

```sh
python3.13 observe.py 15
python3.13 bridge.py stop
```

第一条命令等待最多 15 秒，优先处理手动查看。检测到新笔迹后通常等待约 3.6 秒停笔，再输出末笔附近的局部图。到达等待期限或出现文字问题时可提前返回。输出的 `INK_PNG` 行使用 Base64 编码，务必留在可信的本地环境中。

这是对已保存文件的观察，可能读到已关闭草稿本的上一次内容，范围也可能超出当前视口。仅在需要时启动。添加 `--manual` 可只等手动请求。相同笔迹在半秒内的自动和手动请求可以合并，手动查看仍要回复。循环由调用方控制，结束循环后执行 `stop` 清理在线标记。

## 直接联网的两种模式

- 订阅模式在 Homebrew 或 `/usr/local/bin` 下查找 Codex CLI，检查 `codex login status` 并要求 ChatGPT 登录。使用 [非交互模式](https://developers.openai.com/codex/noninteractive/)，临时目录在正常返回或超时后清理。CLI 需支持 `--ephemeral`、`--ignore-user-config` 和 `--no-subagents`。登录失败时提示检查登录，不切到 API。
- API 模式只请求 `https://api.openai.com/v1/responses`，设置 `store: false`，不跟随重定向。密钥由主程序通过管道传给本地辅助进程。联网请求还受服务方的数据政策约束。
- 两种方式都由用户手动发起。请求进行期间暂时禁用发送按钮。不会把本机队列、其他历史对话或作业文件一并发送。
