package misc;

import data.DataTypes;

// Pure string helpers for the "String + hidden Bool/Enum/String/Float/Int/Tile sub-fields" compound
// encoding used by F_String fields that have FieldDef.compoundSubFields set.
// Format: "primary?key=value&key2=value2" (first "?" splits primary from params).
class CompoundStringTools {

	public static function splitPrimary(raw:Null<String>) : { primary:String, query:String } {
		if( raw==null )
			return { primary:"", query:"" };

		var idx = raw.indexOf("?");
		return idx<0
			? { primary:raw, query:"" }
			: { primary:raw.substr(0,idx), query:raw.substr(idx+1) };
	}

	public static function parseParams(query:String) : Map<String,String> {
		var out = new Map();
		if( query==null || query.length==0 )
			return out;

		for( pair in query.split("&") ) {
			if( pair.length==0 )
				continue;
			var eq = pair.indexOf("=");
			if( eq<0 )
				out.set( StringTools.urlDecode(pair), "" );
			else
				out.set( StringTools.urlDecode(pair.substr(0,eq)), StringTools.urlDecode(pair.substr(eq+1)) );
		}
		return out;
	}

	public static function buildRaw(primary:String, subFields:Array<CompoundSubFieldDef>, values:Map<String,String>) : String {
		if( primary==null )
			primary = "";

		var parts = [];
		for( sf in subFields ) {
			var v = values.get(sf.key);
			switch sf.kind {
				case CF_Bool:
					if( v=="true" )
						parts.push( sf.key+"=true" );

				case CF_Enum, CF_String:
					if( v!=null && v.length>0 )
						parts.push( sf.key+"="+StringTools.urlEncode(v) );

				case CF_Float, CF_Int:
					if( v!=null && v.length>0 )
						parts.push( sf.key+"="+v );

				case CF_Tile:
					// Not url-encoded: the value only holds an identifier, digits and commas
					if( v!=null && v.length>0 )
						parts.push( sf.key+"="+v );
			}
		}

		// Keys that aren't declared as sub-fields (typo, sub-field removed/renamed, value written by
		// another tool) are kept as they are, instead of being silently dropped on the next edit.
		for( k in getUnknownKeys(subFields, values) )
			parts.push( StringTools.urlEncode(k) + "=" + StringTools.replace( StringTools.urlEncode(values.get(k)), "%2C", "," ) );

		return parts.length==0 ? primary : primary+"?"+parts.join("&");
	}

	public static function getUnknownKeys(subFields:Array<CompoundSubFieldDef>, values:Map<String,String>) : Array<String> {
		var out = [];
		for( k in values.keys() )
			if( !Lambda.exists(subFields, sf->sf.key==k) )
				out.push(k);
		out.sort( (a,b)->Reflect.compare(a,b) );
		return out;
	}

	// CF_Tile value format: "TilesetIdentifier,x,y,w,h" (pixel rect in the tileset image)
	public static function buildTileParam(td:data.def.TilesetDef, r:ldtk.Json.TilesetRect) : String {
		return '${td.identifier},${r.x},${r.y},${r.w},${r.h}';
	}

	public static function parseTileParam(v:Null<String>, tilesetUid:Int) : Null<ldtk.Json.TilesetRect> {
		if( v==null )
			return null;

		// Read the rect from the end, so the identifier part is never misread
		var parts = v.split(",");
		if( parts.length<5 )
			return null;

		var n = parts.length;
		var x = Std.parseInt(parts[n-4]);
		var y = Std.parseInt(parts[n-3]);
		var w = Std.parseInt(parts[n-2]);
		var h = Std.parseInt(parts[n-1]);
		if( x==null || y==null || w==null || h==null )
			return null;

		return { tilesetUid:tilesetUid, x:x, y:y, w:w, h:h };
	}

}
