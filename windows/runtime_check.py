"""Offline check used by the Windows installer before activating the new app."""
import importlib
import sys
from pathlib import Path
root = Path(__file__).resolve().parent
for module in ('numpy', 'onnxruntime', 'PIL.Image', 'ssl', 'recognize', 'bridge'):
    importlib.import_module(module)
sys.modules['onnxruntime'].disable_telemetry_events()
if not all((root / 'model' / filename).is_file() for filename in
           ('encoder.int8.onnx', 'decoder.int8.onnx', 'vocab.json')):
    sys.exit(2)
