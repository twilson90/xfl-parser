package xfl.serializer;

import xfl.serializer.Serializer;

class JSONSerializer extends Serializer {
	public override function serialize():String {
		return xfl.JSON2.serialize(document);
	}
}
