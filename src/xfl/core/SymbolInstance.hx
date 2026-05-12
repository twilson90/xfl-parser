package xfl.core;

import xfl.core.Types;

class SymbolInstance extends Instance {
	public var name:String;
	public var symbolType:SymbolType;
	public var firstFrame:Int = 0;
	public var lastFrame:Int = -1;
	public var loop:SymbolLoop = LOOP;
	public var visible:Bool = true;
	public var cacheAsBitmap:Bool = false;
	public var exportAsBitmap:Bool = false;
	public var blendMode:BlendMode = NORMAL;
	public var opaqueBackground:String;
	public var metaData:Map<String, Dynamic>;
	public var symbol(get, never):Symbol;

	public function new(parent:Entity) {
		super(SYMBOL_INSTANCE, parent);
	}

	private inline function get_symbol():Symbol {
		return document.symbols.get(libraryItemName);
	}

	override public function toJSON() {
		return Utils.merge(super.toJSON(), {
			name: name,
			symbolType: symbolType,
			firstFrame: firstFrame,
			lastFrame: lastFrame,
			loop: loop,
			visible: visible,
			cacheAsBitmap: cacheAsBitmap,
			exportAsBitmap: exportAsBitmap,
			blendMode: blendMode,
			opaqueBackground: opaqueBackground,
			metaData: metaData,
		});
	}
}
