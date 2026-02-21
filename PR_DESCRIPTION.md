# PR: Improve Nix dev shell for cross-platform acceleration (macOS Metal, Linux CUDA/ROCm)

## Summary
This PR improves the developer experience for NeuTTS by making the Nix shell GPU-aware across platforms while keeping CPU fallback behavior.

### Included changes
- Add a cross-platform accelerator selector in `flake.nix`:
  - `NEUTTS_ACCEL=auto|cpu|mps|cuda|rocm`
  - `auto` resolves to:
    - `mps` on `aarch64-darwin`
    - `cuda` on Linux when `nvidia-smi` is detected
    - `rocm` on Linux when `rocminfo` or `/opt/rocm` is detected
    - `cpu` otherwise
- Export selected backend as `NEUTTS_ACCEL_SELECTED`.
- Add backend-specific PyTorch wheel indexes (overridable):
  - `PYTORCH_CUDA_INDEX_URL` (default `cu124`)
  - `PYTORCH_ROCM_INDEX_URL` (default `rocm6.2`)
- Install backend-specific PyTorch packages when `cuda`/`rocm` is selected.
- Compile `llama-cpp-python` from source with backend-specific flags:
  - `mps`: `-DGGML_METAL=ON`
  - `cuda`: `-DGGML_CUDA=ON`
  - `rocm`: `-DGGML_HIPBLAS=ON`
- Make phonemizer espeak library path cross-platform by using Nix shared library extension (`.dylib`/`.so`).
- Keep dependency bootstrap deterministic by hashing:
  - shell setup version
  - selected accelerator
  - dependency manifests

## Example improvements
- `examples/basic_example.py` now defaults to best available device (`mps`, `cuda`, then `cpu`) instead of forcing CPU.
- Added optional CLI flags:
  - `--backbone_device`
  - `--codec_device`

## Docs
- Updated README with Linux backend selection examples:
  - `NEUTTS_ACCEL=cuda nix develop`
  - `NEUTTS_ACCEL=rocm nix develop`
  - `NEUTTS_ACCEL=cpu nix develop`

## Why
- Existing setup worked but defaulted to CPU in examples and did not provide an explicit path for Linux NVIDIA/ROCm acceleration.
- This PR makes acceleration behavior explicit, reproducible, and easier to control while preserving sane defaults.

## Validation performed
- macOS (Apple Silicon):
  - `nix develop` succeeded
  - NeuTTS import path succeeded
  - basic example path progressed with MPS available
- CPU override:
  - `NEUTTS_ACCEL=cpu nix develop` succeeded
  - selected backend exported correctly
- Note: CUDA and ROCm runtime validation requires corresponding Linux GPU environments.

## Notes for reviewers
- Generated artifacts (`output*.wav`, local venv folders) are intentionally excluded from this PR.
- Backend-specific behavior is opt-in and guarded by shell-time detection or explicit env override.
