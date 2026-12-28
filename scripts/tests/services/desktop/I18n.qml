pragma Singleton
import QtQuick

// The key itself, with what is put in it.
QtObject {
    function tr(key, args) {
        return args ? key + "(" + args.join() + ")" : key;
    }
    function plural(one, other, count) {
        return tr(count === 1 ? one : other, [count]);
    }
}
