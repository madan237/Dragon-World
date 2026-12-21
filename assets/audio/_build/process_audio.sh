#!/usr/bin/env bash
# Dragon Kingdom audio post-processing pipeline.
# Processes raw WAVs from assets/audio/ into assets/audio/processed/:
#   1. Generates a synthetic cavern impulse response (ir_cavern.wav).
#   2. Trims dead leading/trailing silence from every clip.
#   3. For heavy impact clips (egg_crack.wav, reward_chime.wav), applies true
#      convolution reverb (afir) with ir_cavern.wav and layers a 45-80 Hz
#      sub-bass rumble beneath the clip.
#   4. Loudness-normalizes all clips to -14 LUFS (EBU R128 loudnorm, two-pass
#      when measurable, with safe true-peak limiting for ultra-short clicks).
#
# Usage: bash assets/audio/_build/process_audio.sh

set -euo pipefail

FFMPEG="${FFMPEG:-/opt/homebrew/bin/ffmpeg}"
FFPROBE="${FFPROBE:-/opt/homebrew/bin/ffprobe}"

if [[ ! -x "$FFMPEG" ]]; then
	echo "error: ffmpeg not found at $FFMPEG" >&2
	exit 1
fi

SCRIPT_DIR="$(cd "$(dirname "${BASH_SOURCE[0]}")" && pwd)"
AUDIO_DIR="$(cd "$SCRIPT_DIR/.." && pwd)"
OUT_DIR="$AUDIO_DIR/processed"
IR_PATH="$OUT_DIR/ir_cavern.wav"

SR=44100
TARGET_I="-14"
TARGET_TP="-1.5"
TARGET_LRA="11"

mkdir -p "$OUT_DIR"

TMP_DIR="$(mktemp -d "${TMPDIR:-/tmp}/dk_audio_proc.XXXXXX")"
trap 'rm -rf "$TMP_DIR"' EXIT

# -----------------------------------------------------------------------------
# 1. Synthetic cavern impulse response (ir_cavern.wav)
# -----------------------------------------------------------------------------
# Combines a subtle direct tap, early stone wall reflections (19ms, 34ms, 58ms,
# 89ms), and a dark, exponentially decaying pink-noise diffuse tail (~1.6s).
generate_ir() {
	echo "[ir] generating $IR_PATH"
	"$FFMPEG" -hide_banner -loglevel error -y \
		-f lavfi -i "aevalsrc=if(eq(n\,0)\,0.85\,0)+if(eq(n\,838)\,0.48\,0)+if(eq(n\,1499)\,0.34\,0)+if(eq(n\,2558)\,0.24\,0)+if(eq(n\,3925)\,0.16\,0):s=${SR}:d=1.6" \
		-f lavfi -i "anoisesrc=c=pink:r=${SR}:d=1.6:a=0.7:seed=42" \
		-filter_complex "\
[1:a]highpass=f=110,lowpass=f=3200,aeval='val(0)*min(1,t/0.012)*exp(-t*2.9)':c=same[tail]; \
[0:a]lowpass=f=4800[early]; \
[early][tail]amix=inputs=2:normalize=0:weights='0.8 0.55',afade=t=out:st=1.35:d=0.25,loudnorm=I=-16:TP=-3.0:LRA=11[ir]" \
		-map "[ir]" -ar "$SR" -ac 1 -c:a pcm_s16le "$IR_PATH"
}

is_heavy_clip() {
	case "$1" in
		egg_crack.wav|reward_chime.wav) return 0 ;;
		*) return 1 ;;
	esac
}

get_duration() {
	"$FFPROBE" -v error -show_entries format=duration -of csv=p=0 "$1"
}

# Measure EBU R128 loudness stats using ffmpeg loudnorm print_format=json.
# Prints "I TP LRA THRESH OFFSET" or empty string if unmeasurable (e.g. -inf).
measure_loudnorm() {
	local input="$1"
	local stats
	stats="$("$FFMPEG" -hide_banner -nostats -i "$input" \
		-af "loudnorm=I=${TARGET_I}:TP=${TARGET_TP}:LRA=${TARGET_LRA}:print_format=json" \
		-f null - 2>&1 || true)"

	python3 -c '
import json, re, sys
text = sys.stdin.read()
m = re.search(r"\{\s*\"input_i\".*?\}", text, re.S)
if not m:
    sys.exit(0)
d = json.loads(m.group(0))
vals = [d.get("input_i",""), d.get("input_tp",""), d.get("input_lra",""), d.get("input_thresh",""), d.get("target_offset","")]
if any(v in ("", "-inf", "inf", "nan", "-nan") for v in vals):
    sys.exit(0)
try:
    nums = [float(v) for v in vals]
    if not all(-90.0 <= n <= 40.0 for n in nums[:4]):
        sys.exit(0)
except ValueError:
    sys.exit(0)
print(" ".join(str(v) for v in vals))
' <<< "$stats"
}

# -----------------------------------------------------------------------------
# 2. Trim dead silence
# -----------------------------------------------------------------------------
trim_silence() {
	local src="$1"
	local dst="$2"
	"$FFMPEG" -hide_banner -loglevel error -y -i "$src" \
		-af "silenceremove=start_periods=1:start_threshold=-55dB:start_silence=0.008,areverse,silenceremove=start_periods=1:start_threshold=-55dB:start_silence=0.015,areverse" \
		-ar "$SR" -ac 1 -c:a pcm_f32le "$dst"
}

# -----------------------------------------------------------------------------
# 3. Heavy impact enhancement: afir convolution reverb + 45-80 Hz sub-bass layer
# -----------------------------------------------------------------------------
apply_heavy_fx() {
	local name="$1"
	local src="$2"
	local dst="$3"
	local dur tail_pad total_dur sub_expr sub_gain wet_gain

	dur="$(get_duration "$src")"

	case "$name" in
		egg_crack.wav)
			# Punchy 78 -> 46 Hz impact drop with tight decay + spacious cavern tail
			tail_pad="0.85"
			sub_gain="0.58"
			wet_gain="0.42"
			total_dur="$(python3 -c "print(f'{float(${dur}) + ${tail_pad}:.4f}')")"
			sub_expr="(0.72*sin(2*PI*(46*t+(32/5.5)*(1-exp(-5.5*t))))+0.28*sin(2*PI*56*t))*min(1\,t/0.008)*exp(-t*3.2)"
			;;
		reward_chime.wav)
			# Warm 68 -> 48 Hz harmonic bloom under the shimmering chime + lush cavern tail
			tail_pad="0.75"
			sub_gain="0.34"
			wet_gain="0.36"
			total_dur="$(python3 -c "print(f'{float(${dur}) + ${tail_pad}:.4f}')")"
			sub_expr="(0.65*sin(2*PI*(48*t+(20/2.6)*(1-exp(-2.6*t))))+0.35*sin(2*PI*64*t))*min(1\,t/0.045)*exp(-t*1.65)"
			;;
		*)
			tail_pad="0.80"
			sub_gain="0.42"
			wet_gain="0.38"
			total_dur="$(python3 -c "print(f'{float(${dur}) + ${tail_pad}:.4f}')")"
			sub_expr="sin(2*PI*(48*t+(24/3.5)*(1-exp(-3.5*t))))*min(1\,t/0.015)*exp(-t*2.4)"
			;;
	esac

	"$FFMPEG" -hide_banner -loglevel error -y \
		-i "$src" \
		-i "$IR_PATH" \
		-f lavfi -i "aevalsrc=${sub_expr}:s=${SR}:d=${total_dur}" \
		-filter_complex "\
[0:a]apad=pad_dur=${tail_pad},asplit=2[dry][to_rev]; \
[to_rev][1:a]afir=dry=0:wet=10:irnorm=1,highpass=f=90,lowpass=f=6500[rev]; \
[2:a]highpass=f=45,lowpass=f=80,afade=t=out:st=$(python3 -c "print(f'{max(0.0, float(${total_dur})-0.18):.4f}')"):d=0.18[sub]; \
[dry][rev][sub]amix=inputs=3:normalize=0:weights='1.0 ${wet_gain} ${sub_gain}',silenceremove=start_periods=0:stop_periods=1:stop_threshold=-60dB:stop_silence=0.04,acompressor=threshold=-16dB:ratio=4:attack=3:release=120:makeup=2,alimiter=limit=0.95:level=false[out]" \
		-map "[out]" -ar "$SR" -ac 1 -c:a pcm_f32le "$dst"
}

# -----------------------------------------------------------------------------
# 4. Loudness normalize to -14 LUFS
# -----------------------------------------------------------------------------
NORM_MODE=""
normalize_lufs() {
	local src="$1"
	local dst="$2"
	local measured
	measured="$(measure_loudnorm "$src")"

	if [[ -n "$measured" ]]; then
		read -r m_i m_tp m_lra m_thresh m_offset <<< "$measured"
		# loudnorm's linear gain is capped by true-peak headroom, so a
		# high-crest clip (egg_crack: TP -1.7 dB, LUFS -20) cannot reach
		# -14 LUFS by gain alone. Pre-stage: raise by the measured offset
		# + 3 dB (clamped 0..12 dB) into a lookahead limiter, which
		# squashes the overshoot peaks and raises RMS under the
		# -1.5 dBTP ceiling. Then re-measure and apply the final
		# two-pass loudnorm.
		local pregain="0"
		if [[ "$m_offset" =~ ^[0-9.-]+$ ]]; then
			pregain="$(python3 -c "print(f'{min(12.0, max(0.0, float(${m_offset}) + 3.0)):.2f}')")"
		fi
		local pre="$TMP_DIR/norm_pre_$(basename "$src")"
		"$FFMPEG" -hide_banner -loglevel error -y -i "$src" \
			-af "volume=${pregain}dB,alimiter=limit=0.841:level=false:attack=2:release=100" \
			-ar "$SR" -ac 1 -c:a pcm_f32le "$pre"
		local m2
		m2="$(measure_loudnorm "$pre")"
		if [[ -n "$m2" ]]; then
			read -r m_i m_tp m_lra m_thresh m_offset <<< "$m2"
			"$FFMPEG" -hide_banner -loglevel error -y -i "$pre" \
				-af "loudnorm=I=${TARGET_I}:TP=${TARGET_TP}:LRA=${TARGET_LRA}:measured_I=${m_i}:measured_TP=${m_tp}:measured_LRA=${m_lra}:measured_thresh=${m_thresh}:offset=${m_offset}:linear=true" \
				-ar "$SR" -ac 1 -c:a pcm_s16le "$dst"
		else
			"$FFMPEG" -hide_banner -loglevel error -y -i "$pre" \
				-af "loudnorm=I=${TARGET_I}:TP=${TARGET_TP}:LRA=${TARGET_LRA}" \
				-ar "$SR" -ac 1 -c:a pcm_s16le "$dst"
		fi
		NORM_MODE="two-pass (measured ${m_i} LUFS)"
	else
		# Ultra-short transients (<400ms EBU R128 gating window) can report -inf.
		# Single-pass loudnorm with dynamic mode + true-peak ceiling still lands cleanly.
		"$FFMPEG" -hide_banner -loglevel error -y -i "$src" \
			-af "alimiter=limit=0.841:level=false,loudnorm=I=${TARGET_I}:TP=${TARGET_TP}:LRA=${TARGET_LRA}" \
			-ar "$SR" -ac 1 -c:a pcm_s16le "$dst"
		NORM_MODE="single-pass (short transient)"
	fi
}

# -----------------------------------------------------------------------------
# Main loop
# -----------------------------------------------------------------------------
generate_ir

shopt -s nullglob
raw_files=("$AUDIO_DIR"/*.wav)
if [[ ${#raw_files[@]} -eq 0 ]]; then
	echo "error: no raw WAV files found in $AUDIO_DIR" >&2
	exit 1
fi

echo "[proc] processing ${#raw_files[@]} clips -> $OUT_DIR"
for src in "${raw_files[@]}"; do
	name="$(basename "$src")"
	trimmed="$TMP_DIR/trim_$name"
	fx="$TMP_DIR/fx_$name"
	dst="$OUT_DIR/$name"

	trim_silence "$src" "$trimmed"

	if is_heavy_clip "$name"; then
		apply_heavy_fx "$name" "$trimmed" "$fx"
		normalize_lufs "$fx" "$dst"
		tag=" [HEAVY: afir + 45-80Hz sub]"
	else
		normalize_lufs "$trimmed" "$dst"
		tag=""
	fi
	mode="$NORM_MODE"

	dur_in="$(get_duration "$src")"
	dur_out="$(get_duration "$dst")"
	printf "  %-18s %5.3fs -> %5.3fs  %s%s\n" "$name" "$dur_in" "$dur_out" "$mode" "$tag"
done

echo "[done] wrote processed clips + ir_cavern.wav to $OUT_DIR"
