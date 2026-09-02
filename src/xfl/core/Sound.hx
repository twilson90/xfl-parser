package xfl.core;

import sys.FileSystem;
import xfl.core.Types;
import xfl.DatDecoder;
#if sys
import sys.io.File;
#end

class Sound extends Media {
	public var isMP3:Bool = false;
	public var sampleCount:Int = 0;
	public var sampleRate:Int = 0;
	public var channelCount:Int = 0;
	public var bitsPerSample:Int = 0;
	public var dataLength:Int = 0;

	public function new(document:Document) {
		super(SOUND, document);
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			isMP3: isMP3,
			sampleCount: sampleCount,
			sampleRate: sampleRate,
			channelCount: channelCount,
			bitsPerSample: bitsPerSample,
			dataLength: dataLength,
		});
	}

	override function _recover() {
		#if sys
		if (_data != null)
			return;
		var binData = File.getBytes(binDataPath);
		var result = DatDecoder.decodeAudio(binData, sampleRate, bitsPerSample, channelCount, sampleCount, dataLength);
		_data = result.data;
		_mime = isMP3 ? "audio/mpeg" : "audio/wav";
		#end
	}
}
