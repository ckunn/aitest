struct ShuffleDeck {
    private(set) var order: [Int] = []
    private(set) var position = 0

    var currentIndex: Int? {
        guard order.indices.contains(position) else { return nil }
        return order[position]
    }

    mutating func reset(count: Int) {
        order = Array(0..<count).shuffled()
        position = 0
    }

    mutating func reset(order: [Int]) {
        self.order = order
        position = 0
    }

    mutating func moveNext() {
        guard order.count > 1 else { return }

        if position == order.count - 1 {
            let previousIndex = order[position]
            order.shuffle()
            if order[0] == previousIndex {
                order.swapAt(0, 1)
            }
            position = 0
        } else {
            position += 1
        }
    }

    mutating func movePrevious() {
        guard order.count > 1, position > 0 else { return }
        position -= 1
    }
}
