package xfl.core;

import xfl.core.Types;

class Layer extends Entity {
	public var name:String;
	public var index:Int = 0;
	public var frames:Array<Frame> = [];
	public var visible:Bool = true;
	public var duration:Int = 0;
	public var layerType:LayerType = NONE;
	public var parentLayerIndex:Int = -1;
	public var parentLayer(get, never):Layer;
	public var timeline(get, null):Timeline;

	private var _frameMap:Map<Int, Frame>;

	private inline function get_timeline():Timeline {
		return cast _parent;
	}

	public function get_parentLayer():Layer {
		return parentLayerIndex != -1 ? timeline.layers[parentLayerIndex] : null;
	}

	public function getFrameAt(index:Int):Frame {
		if (_frameMap == null) {
			_frameMap = new Map<Int, Frame>();
			for (frame in frames) {
				for (i in 0...frame.duration) {
					_frameMap.set(frame.index + i, frame);
				}
			}
		}
		return _frameMap.get(index);
	}

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			index: index,
			name: name,
			frames: frames,
			visible: visible,
			duration: duration,
			layerType: layerType,
			parentLayerIndex: parentLayerIndex
		});
	}
}
