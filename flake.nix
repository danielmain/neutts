{
  description = "NeuTTS development shell";

  inputs = {
    nixpkgs.url = "github:NixOS/nixpkgs/nixos-unstable";
    flake-utils.url = "github:numtide/flake-utils";
  };

  outputs = { self, nixpkgs, flake-utils }:
    flake-utils.lib.eachDefaultSystem (system:
      let
        pkgs = import nixpkgs { inherit system; };
        python = pkgs.python312;
        sharedLibExt = pkgs.stdenv.hostPlatform.extensions.sharedLibrary;
        isAppleSilicon = system == "aarch64-darwin";
        isLinux = pkgs.stdenv.isLinux;
      in
      {
        devShells.default = pkgs.mkShell {
          packages = [
            python
            python.pkgs.pip
            python.pkgs.virtualenv
            python.pkgs.setuptools
            python.pkgs.wheel
            pkgs.bashInteractive
            pkgs.cmake
            pkgs.espeak-ng
            pkgs.ffmpeg
            pkgs.gcc
            pkgs.git
            pkgs.libsndfile
            pkgs.ninja
            pkgs.pkg-config
            pkgs.portaudio
            pkgs.uv
          ];

          shellHook = ''
            VENV_DIR=".venv"
            DEPS_STATE_FILE="$VENV_DIR/.deps-state"
            SHELL_SETUP_VERSION="5"
            ACCEL="''${NEUTTS_ACCEL:-auto}"

            if [ "$ACCEL" = "auto" ]; then
              if [ "${if isAppleSilicon then "1" else "0"}" = "1" ]; then
                ACCEL="mps"
              elif [ "${if isLinux then "1" else "0"}" = "1" ] && command -v nvidia-smi >/dev/null 2>&1; then
                ACCEL="cuda"
              elif [ "${if isLinux then "1" else "0"}" = "1" ] && { command -v rocminfo >/dev/null 2>&1 || [ -d /opt/rocm ]; }; then
                ACCEL="rocm"
              else
                ACCEL="cpu"
              fi
            fi

            if ! printf "%s" "$ACCEL" | grep -Eq "^(cpu|mps|cuda|rocm)$"; then
              echo "Unsupported NEUTTS_ACCEL='$ACCEL' (use cpu|mps|cuda|rocm|auto)"
              return 1
            fi

            export NEUTTS_ACCEL_SELECTED="$ACCEL"
            export PYTORCH_CUDA_INDEX_URL="''${PYTORCH_CUDA_INDEX_URL:-https://download.pytorch.org/whl/cu124}"
            export PYTORCH_ROCM_INDEX_URL="''${PYTORCH_ROCM_INDEX_URL:-https://download.pytorch.org/whl/rocm6.2}"
            DEPS_HASH="$(
              printf "%s\n%s\n%s\n" "$SHELL_SETUP_VERSION" "$ACCEL" "$(cksum pyproject.toml requirements-dev.txt | cksum | awk '{print $1}')" \
                | cksum \
                | awk '{print $1}'
            )"

            export CFLAGS="-I${pkgs.portaudio}/include $CFLAGS"
            export CPPFLAGS="-I${pkgs.portaudio}/include $CPPFLAGS"
            export LDFLAGS="-L${pkgs.portaudio}/lib -L${pkgs.libsndfile}/lib $LDFLAGS"
            export DYLD_LIBRARY_PATH="${pkgs.portaudio}/lib:${pkgs.libsndfile}/lib:$DYLD_LIBRARY_PATH"
            export PKG_CONFIG_PATH="${pkgs.portaudio}/lib/pkgconfig:${pkgs.libsndfile}/lib/pkgconfig:$PKG_CONFIG_PATH"
            export PHONEMIZER_ESPEAK_PATH="${pkgs.espeak-ng}/bin/espeak-ng"
            export PHONEMIZER_ESPEAK_LIBRARY="${pkgs.espeak-ng}/lib/libespeak-ng${sharedLibExt}"

            if [ ! -d "$VENV_DIR" ]; then
              ${python}/bin/python -m venv "$VENV_DIR"
            fi

            source "$VENV_DIR/bin/activate"

            if [ ! -f "$DEPS_STATE_FILE" ] || [ "$(cat "$DEPS_STATE_FILE")" != "$DEPS_HASH" ]; then
              python -m pip install --upgrade pip setuptools wheel
              pip install -e ".[all]" -r requirements-dev.txt

              if [ "$ACCEL" = "cuda" ]; then
                pip install --upgrade --force-reinstall \
                  --index-url "$PYTORCH_CUDA_INDEX_URL" \
                  torch torchvision torchaudio
              elif [ "$ACCEL" = "rocm" ]; then
                pip install --upgrade --force-reinstall \
                  --index-url "$PYTORCH_ROCM_INDEX_URL" \
                  torch torchvision torchaudio
              fi

              if [ "$ACCEL" = "mps" ]; then
                CMAKE_ARGS="-DGGML_METAL=ON" FORCE_CMAKE=1 \
                  pip install --upgrade --force-reinstall --no-cache-dir --no-deps --no-binary=llama-cpp-python llama-cpp-python
              elif [ "$ACCEL" = "cuda" ]; then
                CMAKE_ARGS="-DGGML_CUDA=ON" FORCE_CMAKE=1 \
                  pip install --upgrade --force-reinstall --no-cache-dir --no-deps --no-binary=llama-cpp-python llama-cpp-python
              elif [ "$ACCEL" = "rocm" ]; then
                CMAKE_ARGS="-DGGML_HIPBLAS=ON" FORCE_CMAKE=1 \
                  pip install --upgrade --force-reinstall --no-cache-dir --no-deps --no-binary=llama-cpp-python llama-cpp-python
              fi

              echo "$DEPS_HASH" > "$DEPS_STATE_FILE"
            fi
          '';
        };
      });
}
