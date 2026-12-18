import Foundation
import Testing
@testable import FolioKit

struct ListOrderTests {
    @Test func movesRowsLikeOnMove() {
        #expect(ListOrder.moved([1, 2, 3, 4], from: [0], to: 3) == [2, 3, 1, 4])
        #expect(ListOrder.moved([1, 2, 3, 4], from: [3], to: 0) == [4, 1, 2, 3])
        #expect(ListOrder.moved([1, 2, 3, 4], from: [1], to: 4) == [1, 3, 4, 2])
        #expect(ListOrder.moved([1, 2, 3], from: [1], to: 2) == [1, 2, 3])
        #expect(ListOrder.moved([1, 2, 3], from: [9], to: 0) == [1, 2, 3])
    }
}
