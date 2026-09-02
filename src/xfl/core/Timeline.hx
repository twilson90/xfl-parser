package xfl.core;

class Timeline extends Entity {
	public var name:String;
	public var layers:Array<Layer> = [];
	public var duration:Int = 0;
	public var frames(get, never):Array<Frame>;
	public var symbol(get, never):Symbol;

	private var _layerMap:Map<Int, Layer>;

	public function getLayer(index:Int):Layer {
		if (_layerMap == null) {
			_layerMap = new Map();
			for (layer in layers) {
				_layerMap.set(layer.index, layer);
			}
		}
		return _layerMap.get(index);
	}

	public function get_symbol():Symbol {
		return Std.isOfType(_parent, Symbol) ? cast _parent : null;
	}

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
		for (layer in layers) {
			var frame = layer.getFrameAt(index);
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
