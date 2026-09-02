package;

import xfl.parser.XFLParser;
import xfl.serializer.JSONSerializer;

class TestRecover {
	static function main() {
		var args = Sys.args();
		var xflPath = args[0];
		var t1 = Sys.time();

		var parser = new XFLParser();
		parser.parse(xflPath);
		var t2 = Sys.time();
		trace("Parsing took ", (t2 - t1), " ms");
		parser.recoverMedia(true);
	}
}
