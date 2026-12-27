@testable import kmap

extension Gate {
    var value: Value {
        get async {
            await withCheckedContinuation { waiter in whenOpen { waiter.resume(returning: $0) } }
        }
    }
}
