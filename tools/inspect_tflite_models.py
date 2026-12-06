#!/usr/bin/env python3
"""Print tensor signatures and built-in operator counts for pinned TFLite models.

Install the parser dependencies from tools/requirements-model-inspection.txt.
This script inspects FlatBuffer metadata only; it does not run inference.
"""

from __future__ import annotations

import argparse
import hashlib
import json
from pathlib import Path
import sys

try:
    import tflite
except ImportError as exc:
    raise SystemExit(
        "Missing TFLite schema parser. Install with: "
        "python -m pip install -r tools/requirements-model-inspection.txt"
    ) from exc


def enum_names(enum_type: object) -> dict[int, str]:
    return {
        value: name
        for name, value in vars(enum_type).items()
        if isinstance(value, int) and not name.startswith("__")
    }


def digest(data: bytes) -> str:
    return hashlib.sha256(data).hexdigest()


def tensor_record(graph: object, index: int, tensor_types: dict[int, str]) -> dict[str, object]:
    tensor = graph.Tensors(index)
    raw_name = tensor.Name()
    return {
        "index": index,
        "name": raw_name.decode("utf-8", "replace") if raw_name else "",
        "shape": [tensor.Shape(i) for i in range(tensor.ShapeLength())],
        "type": tensor_types.get(tensor.Type(), str(tensor.Type())),
    }


def inspect_model(path: Path, expected: dict[str, object], tensor_types: dict[int, str], op_names: dict[int, str]) -> dict[str, object]:
    data = path.read_bytes()
    actual_hash = digest(data)
    if len(data) != expected["bytes"] or actual_hash != expected["sha256"]:
        raise ValueError(f"Pinned model integrity mismatch: {path.name}")

    model = tflite.Model.GetRootAsModel(data, 0)
    if model.SubgraphsLength() != 1:
        raise ValueError(f"Expected one subgraph in {path.name}, found {model.SubgraphsLength()}")
    graph = model.Subgraphs(0)
    inputs = [tensor_record(graph, graph.Inputs(i), tensor_types) for i in range(graph.InputsLength())]
    outputs = [tensor_record(graph, graph.Outputs(i), tensor_types) for i in range(graph.OutputsLength())]

    operators: dict[str, int] = {}
    for i in range(graph.OperatorsLength()):
        operator = graph.Operators(i)
        code = model.OperatorCodes(operator.OpcodeIndex())
        builtin_id = code.BuiltinCode()
        name = op_names.get(builtin_id, f"BUILTIN_{builtin_id}")
        custom = code.CustomCode()
        if custom:
            name += ":" + custom.decode("utf-8", "replace")
        operators[name] = operators.get(name, 0) + 1

    return {
        "file": path.name,
        "bytes": len(data),
        "sha256": actual_hash,
        "inputs": inputs,
        "outputs": outputs,
        "operatorCount": sum(operators.values()),
        "operators": dict(sorted(operators.items())),
    }


def main() -> int:
    parser = argparse.ArgumentParser(description=__doc__)
    parser.add_argument(
        "model_directory",
        nargs="?",
        type=Path,
        default=Path(__file__).resolve().parents[1] / "models" / "face_landmarker_float16_1",
        help="directory containing model_manifest.json and the pinned .tflite files",
    )
    args = parser.parse_args()
    directory = args.model_directory.resolve()
    manifest = json.loads((directory / "model_manifest.json").read_text(encoding="utf-8"))
    tensor_types = enum_names(tflite.TensorType)
    op_names = enum_names(tflite.BuiltinOperator)
    models = [
        inspect_model(directory / item["name"], item, tensor_types, op_names)
        for item in manifest["files"]
    ]
    print(json.dumps({"bundleSha256": manifest["bundleSha256"], "models": models}, indent=2))
    return 0


if __name__ == "__main__":
    sys.exit(main())
