package xfl;

import haxe.io.Bytes;

enum AudioType {
	WAV;
	MP3;
	AIFF;
	Unknown;
}

class AudioTypeDetection {
	public static function detect(data:Bytes):AudioType {
		if (isWAV(data))
			return AudioType.WAV;
		if (isMP3(data))
			return AudioType.MP3;
		if (isAIFF(data))
			return AudioType.AIFF;
		return AudioType.Unknown;
	}

	public static function detectMime(data:Bytes):String {
		switch (detect(data)) {
			case AudioType.WAV:
				return "audio/wav";
			case AudioType.MP3:
				return "audio/mpeg";
			case AudioType.AIFF:
				return "audio/aiff";
			default:
				return "audio/unknown";
		}
	}

	public static function isWAV(data:Bytes):Bool {
		return data.length >= 12 && data.getString(0, 4) == "RIFF" && data.getString(8, 4) == "WAVE";
	}

	public static function isMP3(data:Bytes):Bool {
		if (data.length < 3)
			return false;
		if (data.getString(0, 3) == "ID3")
			return true;
		if (data.length >= 2) {
			var b0 = data.get(0);
			var b1 = data.get(1);
			return b0 == 0xFF && (b1 & 0xE0) == 0xE0;
		}
		return false;
	}

	public static function isAIFF(data:Bytes):Bool {
		return data.length >= 12 && data.getString(0, 4) == "FORM" && data.getString(8, 4) == "AIFF";
	}
}
