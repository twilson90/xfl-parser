package xfl.core;

import xfl.core.Types;

class Frame extends Entity {
	public var layer(get, null):Layer;
	public var name:String;
	public var index:Int = 0;
	public var duration:Int = 1;
	public var tween:Tween;
	public var actionScript:String;
	public var elements:Array<Element> = [];
	public var next(get, never):Frame;
	public var firstSymbolInstance(get, never):SymbolInstance;

	private inline function get_layer():Layer {
		return cast parent;
	}

	public function get_next():Frame {
		return layer.getFrameAt(index + duration);
	}

	public function get_firstSymbolInstance():SymbolInstance {
		for (element in elements) {
			if (element._type == ElementType.SYMBOL_INSTANCE) {
				return cast element;
			}
		}
		return null;
	}

	public override function toJSON() {
		return Utils.merge(super.toJSON(), {
			name: name,
			index: index,
			duration: duration,
			tween: tween,
			actionScript: actionScript,
			elements: elements,
		});
	}
}
