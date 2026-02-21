import os
import soundfile as sf
from neutts import NeuTTS
import torch


def _default_torch_device():
    if torch.backends.mps.is_available():
        return "mps"
    if torch.cuda.is_available():
        return "cuda"
    return "cpu"


def main(
    input_text,
    ref_audio_path,
    ref_text,
    backbone,
    output_path="output.wav",
    backbone_device=None,
    codec_device=None,
):
    if not ref_audio_path or not ref_text:
        print("No reference audio or text provided.")
        return None

    backbone_device = backbone_device or _default_torch_device()
    codec_device = codec_device or _default_torch_device()

    # Initialize NeuTTS with the desired model and codec
    tts = NeuTTS(
        backbone_repo=backbone,
        backbone_device=backbone_device,
        codec_repo="neuphonic/neucodec",
        codec_device=codec_device,
    )

    # Check if ref_text is a path if it is read it if not just return string
    if ref_text and os.path.exists(ref_text):
        with open(ref_text, "r") as f:
            ref_text = f.read().strip()

    if not os.path.exists(ref_audio_path.replace(".wav", ".pt")):
        print("Encoding reference audio")
        ref_codes = tts.encode_reference(ref_audio_path)
        torch.save(ref_codes, ref_audio_path.replace(".wav", ".pt"))
    else:
        print("Loading pre-encoded reference audio")
        ref_codes = torch.load(ref_audio_path.replace(".wav", ".pt"))

    print(f"Generating audio for input text: {input_text}")
    wav = tts.infer(input_text, ref_codes, ref_text)

    print(f"Saving output to {output_path}")
    sf.write(output_path, wav, 24000)


if __name__ == "__main__":
    # get arguments from command line
    import argparse

    parser = argparse.ArgumentParser(description="NeuTTS Example")
    parser.add_argument(
        "--input_text",
        type=str,
        required=True,
        help="Input text to be converted to speech",
    )
    parser.add_argument(
        "--ref_audio", type=str, default="./samples/jo.wav", help="Path to reference audio file"
    )
    parser.add_argument(
        "--ref_text",
        type=str,
        default="./samples/jo.txt",
        help="Reference text corresponding to the reference audio",
    )
    parser.add_argument(
        "--output_path",
        type=str,
        default="output.wav",
        help="Path to save the output audio",
    )
    parser.add_argument(
        "--backbone",
        type=str,
        default="neuphonic/neutts-nano",
        help="Huggingface repo containing the backbone checkpoint",
    )
    parser.add_argument(
        "--backbone_device",
        type=str,
        default=None,
        help="Device for backbone model (cpu, mps, cuda). Defaults to best available.",
    )
    parser.add_argument(
        "--codec_device",
        type=str,
        default=None,
        help="Device for codec model (cpu, mps, cuda). Defaults to best available.",
    )
    args = parser.parse_args()
    main(
        input_text=args.input_text,
        ref_audio_path=args.ref_audio,
        ref_text=args.ref_text,
        backbone=args.backbone,
        output_path=args.output_path,
        backbone_device=args.backbone_device,
        codec_device=args.codec_device,
    )
