package;

import xfl.parser.XFLParser;
import xfl.serializer.JSONSerializer;

class TestExport {
	static function main() {
		var args = Sys.args();
		var xflPath = args[0];
		var t1 = Sys.time();

		var parser = new XFLParser();
		parser.parse(xflPath);
		var t2 = Sys.time();
		trace("parse: " + (t2 - t1) + " secs");

		var serializer = new JSONSerializer(parser.document);
		serializer.export("./out");
		var t3 = Sys.time();
		trace("export: " + (t3 - t2) + " secs");

		serializer.exportZip("./out/test.zip");
		var t4 = Sys.time();
		trace("zip: " + (t4 - t3) + " secs");
	}
}
