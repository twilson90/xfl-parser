package xfl.core;

import xfl.core.Types;

using StringTools;

class EdgeIterator {
	var input:String;
	var position:Int = 0;

	public function new(input:String) {
		this.input = input;
	}

	public function hasNext():Bool {
		return position < input.length;
	}

	private static function parseValue(buffer:String, values:Array<Float>) {
		// todo: work out what S<DIGIT> means and handle it properly
		if (buffer.length == 0)
			return;
		var value:Float;
		if (buffer.charCodeAt(0) == "#".code) {
			value = Utils.parseXflFixed(buffer) / 20.0;
		} else {
			value = Std.parseFloat(buffer) / 20.0;
		}
		values.push(value);
	}

	public function next():EdgeType {
		skipUntilCommand();
		position++;

		var values:Array<Float> = [];
		var buffer = new StringBuf();
		var typeChar:Null<Int> = null;

		while (position < input.length && input.charCodeAt(position) != "!".code) {
			var char = input.charCodeAt(position);
			switch (char) {
				case " ".code, "\n".code, "\r".code, "\t".code:
					parseValue(buffer.toString(), values);
					buffer = new StringBuf();
				case "/".code, "|".code, "[".code:
					typeChar = char;
					parseValue(buffer.toString(), values);
					buffer = new StringBuf();
				default:
					buffer.addChar(char);
			}
			position++;
		}
		parseValue(buffer.toString(), values);
		// buffer = new StringBuf();

		var e:EdgeType;
		switch (typeChar) {
			case "|".code, "/".code:
				return LINE(values[0], values[1], values[2], values[3]);
			case "[".code:
				return CURVE(values[0], values[1], values[2], values[3], values[4], values[5]);
			default:
				throw "Unknown path command type: " + typeChar;
		}
	}

	inline private function skipUntilCommand() {
		while (position < input.length && input.charAt(position) != "!") {
			position++;
		}
	}

	private static function isCommandChar(c:String):Bool {
		switch (c) {
			case "!", "|", "/", "[":
				return true;
			default:
				return false;
		}
	}
}
