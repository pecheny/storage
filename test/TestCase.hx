import haxe.Json;
import fu.Serializable;
import utest.Assert;
import utest.Async;

class TestCase extends utest.Test {
    var foo:Foo;
    var bar:Bar;
    var fixArray:Array<Bar>;
    var descr:Dynamic;
    var originalClpInst:Bar;

    public function setup() {
        foo = new Foo();
        bar = foo.cl;
        fixArray = foo.fixedBars;
        switch foo.clp {
            case ClassParam(inst):
                originalClpInst = inst;
            default:
        }

        var data = '{
            "intVar":6,
            "map":[["key", "newVal"]],
            "mapi":[["key", 5]],
            "mapb":[["key", true]],
            "cl": { "stringVar": "rts", "strings": [["foo", "bar"]] },
            "nullableBar": { "stringVar": "nbar", "strings": [["foo", "bar"]] },
            "enu": {"C":{}},
            "fold": { "Folded":{"a":{"Bfo":{}}}},
            "dataEnum": { "DataParam":{"data":{"value": "NEW DATA"}}},
            "boolVar": false,
            "fixedBars": [{ "stringVar": "fixed", "strings": [["foo", "bar"]] }],
            "bars": [{ "stringVar": "ttt", "strings": [["foo", "bar"]] }],
             "tdTomap" : [["Bar",2]],
             "fo" : {"Afo" : {"v" : "foo"}},
             "clp" : {"ClassParam" : {"inst" : {"stringVar" : "str", "strings" : [["str"]]}}},
             "deep" : {"Inner" : {"i" : {"WithClass" : {"inst" : {"stringVar" : "deepbar", "strings" : [["x"]]}}}}},
             "enus" : [{"ClassParam" : {"inst" : {"stringVar" : "enubar", "strings" : [["e"]]}}}, {"C" : {}}],
             "mapA" : [["keyA", {"ClassParam" : {"inst" : {"stringVar" : "mapbar", "strings" : [["m"]]}}}]]
        }';
        descr = Json.parse(data);

        foo.load(descr);
        trace(foo.dump());
    }

    function testDump() {
        Assert.isTrue(deepEqual(descr, foo.dump()));
    }

    function testNullableItemCtrValuePresent() {
        var f = new Foo();
        var pre = f.nullableBar;
        f.load(descr);
        Assert.isTrue(pre != f.nullableBar, "itemCtr should construct a fresh instance on load");
        Assert.equals("nbar", f.nullableBar.stringVar);
        Assert.equals("foo", f.nullableBar.strings[0][0]);
        Assert.equals("bar", f.nullableBar.strings[0][1]);
    }

    function testNullableItemCtrValueAbsent() {
        var f = new Foo();
        var data = Json.parse(Json.stringify(descr));
        Reflect.deleteField(data, "nullableBar");
        f.load(data);
        Assert.isNull(f.nullableBar);
    }

    function isPrimitive(v:Any):Bool {
        return Std.isOfType(v, Int) || Std.isOfType(v, Float) || Std.isOfType(v, Bool) || Std.isOfType(v, String);
    }

    // for used cases only
    function deepEqual(a:Dynamic, b:Dynamic) {
        if (isPrimitive(a))
            return a == b;
        if (Std.isOfType(a, Array)) {
            if (!Std.isOfType(b, Array))
                return false;
            var a:Array<Dynamic> = cast a;
            var b:Array<Dynamic> = cast b;
            if (a.length != b.length)
                return false;
            for (i in 0...a.length) {
                if (!deepEqual(a[i], b[i]))
                    return false;
            }
        } else {
            var keys = Reflect.fields(a);
            for (key in keys)
                if (!deepEqual(Reflect.field(a, key), Reflect.field(b, key)))
                    return false;
        }
        return true;
    }

    function specField() {
        foo.boolVar == false;
        foo.intVar == 6;
    }

    function specMap() {
        foo.map["key"] == "newVal";
        foo.tdTomap.exists("Foo") == false;
        foo.tdTomap.get("Bar") == 2;
    }

    function specClass() {
        bar == foo.cl;
        bar.stringVar == "rts";
        bar.strings[0][1] == "bar";
    }

    function specDynArray() {
        foo.bars[0].stringVar == "ttt";
    }

    function specFixArray() {
        fixArray == foo.fixedBars;
        foo.fixedBars[0].stringVar == "fixed";
    }

    function specEnum() {
        foo.enu.match(C) == true;
        foo.fold.match(Folded(Bfo)) == true;
        var s = switch foo.dataEnum {
            case DataParam(data):
                data.value == "NEW DATA";
            case _: false;
        };
        s == true;
    }

    function test_ClassParam() {
        var inst:Bar = switch foo.clp {
            case ClassParam(inst):
                inst;
            case other:
                Assert.fail("expected ClassParam, got " + other);
                null;
        };
        Assert.isTrue(Std.isOfType(inst, Bar));
        Assert.equals(inst.stringVar, "str");
        Assert.isTrue(deepEqual(inst.strings, [["str"]]));
        Assert.isFalse(inst == originalClpInst, "class argument must be freshly constructed, not the instance from field init");
        Assert.isFalse(inst == bar, "class argument must be freshly constructed, not foo.cl");
        Assert.isFalse(inst == fixArray[0], "class argument must be freshly constructed, not fixedBars[0]");
    }

    function test_MissingClassArg() {
        // descr minus the class argument payload: clp.ClassParam has no "inst".
        // (A payload with only clp would crash on earlier fields that cannot
        // load from missing data, e.g. cl -> Bar.load(null).)
        var data:Dynamic = Json.parse(Json.stringify(descr));
        Reflect.deleteField(data.clp.ClassParam, "inst");
        var f = new Foo();
        var e:Dynamic = try {
            f.load(data);
            null;
        } catch (e:Dynamic)
            e;
        Assert.notNull(e, "expected an error when a class argument's data is missing");
        var msg = Std.string(e);
        Assert.stringContains("clp", msg);
        Assert.stringContains("ClassParam", msg);
        Assert.stringContains("inst", msg);
    }

    function test_DeepEnumInEnum() {
        // Outer.Inner(i:Inner) with Inner.WithClass(inst:Bar): a Serializable class arg
        // reached through two levels of nested enum ctors must load as a real Bar.
        var inner:Inner = switch foo.deep {
            case Outer.Inner(i):
                i;
            case other:
                Assert.fail("expected Outer.Inner, got " + other);
                null;
        };
        var inst:Bar = switch inner {
            case WithClass(inst):
                inst;
            case other:
                Assert.fail("expected Inner.WithClass, got " + other);
                null;
        };
        Assert.isTrue(Std.isOfType(inst, Bar));
        Assert.equals(inst.stringVar, "deepbar");
        Assert.isTrue(deepEqual(inst.strings, [["x"]]));
    }

    function test_EnumInArray() {
        // enum inside an Array field: elements must be deserialized, not raw-assigned.
        switch foo.enus[0] {
            case ClassParam(inst):
                Assert.isTrue(Std.isOfType(inst, Bar));
                Assert.equals(inst.stringVar, "enubar");
                Assert.isTrue(deepEqual(inst.strings, [["e"]]));
            case other:
                Assert.fail("expected ClassParam, got " + other);
        }
        Assert.isTrue(foo.enus[1].match(C));
    }

    function test_EnumInMap() {
        // enum inside a Map field: values must be deserialized, not raw-assigned.
        var v:A = foo.mapA.get("keyA");
        switch v {
            case ClassParam(inst):
                Assert.isTrue(Std.isOfType(inst, Bar));
                Assert.equals(inst.stringVar, "mapbar");
                Assert.isTrue(deepEqual(inst.strings, [["m"]]));
            case other:
                Assert.fail("expected ClassParam, got " + other);
        }
    }

    function test_StructArgStillNullWhenMissing() {
        // struct (non-class) ctor args keep the unguarded behavior:
        // absent key assigns null instead of throwing.
        var data:Dynamic = Json.parse(Json.stringify(descr));
        Reflect.deleteField(data.dataEnum.DataParam, "data");
        var f = new Foo();
        f.load(data);
        switch f.dataEnum {
            case DataParam(data):
                Assert.isNull(data);
            case other:
                Assert.fail("expected DataParam, got " + other);
        }
    }
}

class Foo implements Serializable {
    // @:serialize(load=haxe.ds.Vector.fromArrayCopy, dump=a->"" + a.toArray()) public var vec:haxe.ds.Vector<Int>;
    @:serialize public var intVar:Int = 5;
    @:serialize public var boolVar:Bool = true;

    @:serialize public var cl:Bar = new Bar();
    @:serialize public var map:Map<String, String> = ["key" => "val"];
    @:serialize public var mapi:Map<String, Int> = ["key" => 4];
    @:serialize public var mapb:Map<String, Bool> = ["key" => true];

    @:serialize(itemCtr = new Bar()) public var bars:Array<Bar> = [];
    @:serialize(itemCtr = new Bar()) public var nullableBar:Bar = new Bar();
    @:serialize(fixedArray = true) public var fixedBars:Array<Bar> = [new Bar()];

    @:serialize public var data:DataParam = {value: "DATA"};
    @:serialize public var enu:A = IntParam(5);
    @:serialize public var fold:A = Folded(Afo("afo"));
    @:serialize public var dataEnum:A = DataParam({value: "DATA"});
    @:serialize public var abstr:DialogUri = "dialog";
    @:serialize public var roomEnumAbstract:DummyRoomType = red;
    @:serialize(skipNullLoad = true) public var tdTomap:ToMap = ["Foo" => 1];
    @:serialize(skipNullLoad = true) public var arrtdTomap:Array<ToMap> = [];

    @:serialize var fo:Folded = Afo("foo");

    @:serialize public var clp:A = ClassParam(new Bar());
    @:serialize public var deep:Outer = Inner(Plain);
    @:serialize public var enus:Array<A> = [];
    @:serialize public var mapA:Map<String, A> = ["m" => IntParam(1)];

    public function new() {}
}

typedef ToMap = Map<String, Int>;
abstract DialogUri(String) to String from String {}

enum abstract DummyRoomType(Int) to Int {
    var red = 0xa03030;
    var green = 0x30a044;
}

typedef DataParam = {
    value:String,
}

enum Folded {
    Afo(v:String);
    Bfo;
}

enum A {
    IntParam(intVar:Int);
    StringPara(strVar:String);
    DataParam(data:DataParam);
    Folded(a:Folded);
    ClassParam(inst:Bar);
    C;
}

enum Inner {
    WithClass(inst:Bar);
    Plain;
}

enum Outer {
    Inner(i:Inner);
}

class Bar implements Serializable {
    @:serialize public var stringVar:String = "str";
    @:serialize public var strings:Array<Array<String>> = [["str"]];

    public function new() {}

    public function dump() {
        trace('dumping bar');
    }
}
