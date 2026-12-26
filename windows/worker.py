"""One line of JSON per request. No listening sockets, shell commands or arbitrary paths."""
import json
import sys
from functools import lru_cache


@lru_cache(maxsize=1)
def engine():
    from recognize import Engine, ort
    ort.disable_telemetry_events()
    return Engine()


def respond(request):
    if request['op'] == 'tex':
        from export import document
        doc = json.loads(request['input'])['doc']
        return document(doc)
    if request['op'] == 'recognize':
        from recognize import recognize_payload
        payload = request['input']
        if request.get('han'):
            multi = json.loads(payload)
            multi['han'] = request['han']
            payload = json.dumps(multi, ensure_ascii=False, separators=(',', ':'))
        return recognize_payload(payload.encode('utf-8'), request['preferX'], engine_factory=engine)
    raise ValueError('未知处理请求')


if __name__ == '__main__':
    for raw in sys.stdin.buffer:
        try:
            result = {'text': respond(json.loads(raw))}
        except (ImportError, OSError):
            result = {'error': '无法加载本机识别组件。请检查安装文件和 Visual C++ x64 运行库。'}
        except ValueError as error:
            result = {'error': str(error)[:300]}
        except Exception:
            result = {'error': '处理未完成，原稿已保留。请检查输入或重新安装。'}
        print(json.dumps(result, ensure_ascii=False, separators=(',', ':')), flush=True)
