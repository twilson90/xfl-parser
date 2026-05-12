package xfl.core;

class Timeline extends Entity {
	public var name:String;
	public var layers:Array<Layer> = [];
	public var duration:Int = 0;
	public var frames(get, never):Array<Frame>;

	public function get_frames():Array<Frame> {
		var result:Array<Frame> = [];
		for (layer in layers) {
			for (frame in layer.frames) {
				result.push(frame);
			}
		}
		return result;
	}

	public function getElements(index:Int):Array<Element> {
		var result:Array<Element> = [];
		for (frame in getFrames(index)) {
			for (element in frame.elements) {
				result.push(element);
			}
		}
		return result;
	}

	public function getFrames(index:Int):Array<Frame> {
		var result:Array<Frame> = [];
		var len = layers.length;
		for (i in 0...len) {
			var frame = layers[len - 1 - i].getFrameAt(index);
			if (frame != null) {
				result.push(frame);
			}
		}
		return result;
	}

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			name: name,
			layers: layers,
			duration: duration,
		});
	}
}
