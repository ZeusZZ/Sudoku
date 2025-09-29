//
//  DLXSolver.swift
//  Sudoku
//
//  Created by zZ on 2025/9/28.
//

// MARK: - Dancing Links Solver
class DLXSolver {
    private class Node {
        var left: Node!
        var right: Node!
        var up: Node!
        var down: Node!
        var column: ColumnNode!
    }

    private class ColumnNode: Node {
        var size = 0
        var name: String
        init(name: String) {
            self.name = name
            super.init()
            self.column = self
        }
    }

    private var header: ColumnNode
    private var solution: [Node] = []
    private var solutionsCount = 0
    private var solutionsLimit = 1

    init() {
        header = ColumnNode(name: "header")
        header.left = header
        header.right = header
        header.up = header
        header.down = header
    }

    // 构建数独精确覆盖矩阵
    static func buildMatrix(board: [Int]) -> DLXSolver {
        let solver = DLXSolver()

        // 324 列约束： (cell,row,col,box)
        var columns: [ColumnNode] = []
        for i in 0..<324 {
            let col = ColumnNode(name: "\(i)")
            col.up = col
            col.down = col
            solver.header.left.right = col
            col.right = solver.header
            col.left = solver.header.left
            solver.header.left = col
            columns.append(col)
        }

        func addRow(row: Int, col: Int, num: Int) {
            var rowNodes: [Node] = []
            func makeNode(colIndex: Int) -> Node {
                let col = columns[colIndex]
                let node = Node()
                node.column = col
                node.down = col
                node.up = col.up
                col.up.down = node
                col.up = node
                col.size += 1
                return node
            }

            // 四个约束索引
            let box = (row/3)*3 + col/3
            let indices = [
                row*9 + col,             // cell constraint
                81 + row*9 + num,        // row constraint
                162 + col*9 + num,       // col constraint
                243 + box*9 + num        // box constraint
            ]

            for i in indices {
                rowNodes.append(makeNode(colIndex: i))
            }

            // 链接成环
            for i in 0..<rowNodes.count {
                rowNodes[i].right = rowNodes[(i+1)%4]
                rowNodes[i].left = rowNodes[(i+3)%4]
            }
        }

        for row in 0..<9 {
            for col in 0..<9 {
                let val = board[row*9+col]
                if val == 0 {
                    for num in 0..<9 {
                        addRow(row: row, col: col, num: num)
                    }
                } else {
                    addRow(row: row, col: col, num: val-1)
                }
            }
        }

        return solver
    }

    // 覆盖与恢复操作
    private func cover(_ col: ColumnNode) {
        col.right.left = col.left
        col.left.right = col.right
        var i = col.down!
        while i !== col {
            var j = i.right!
            while j !== i {
                j.down.up = j.up
                j.up.down = j.down
                j.column.size -= 1
                j = j.right
            }
            i = i.down
        }
    }

    private func uncover(_ col: ColumnNode) {
        var i = col.up!
        while i !== col {
            var j = i.left!
            while j !== i {
                j.column.size += 1
                j.down.up = j
                j.up.down = j
                j = j.left
            }
            i = i.up
        }
        col.right.left = col
        col.left.right = col
    }

    // DLX 搜索
    private func search(k: Int) {
        if header.right === header {
            solutionsCount += 1
            return
        }
        if solutionsCount >= solutionsLimit { return }

        // 选择列（最小 size）
        var c = header.right as! ColumnNode
        var minSize = c.size
        var j = c.right as! ColumnNode
        while j !== header {
            if j.size < minSize {
                c = j
                minSize = j.size
            }
            j = j.right as! ColumnNode
        }

        cover(c)

        var r = c.down!
        while r !== c {
            solution.append(r)
            var j = r.right!
            while j !== r {
                cover(j.column)
                j = j.right
            }
            search(k: k+1)
            solution.removeLast()

            j = r.left!
            while j !== r {
                uncover(j.column)
                j = j.left
            }
            r = r.down!
            if solutionsCount >= solutionsLimit { break }
        }

        uncover(c)
    }

    // 对外接口：解数独，返回解个数（最多 limit）
    func solve(limit: Int = 1) -> Int {
        solutionsLimit = limit
        solutionsCount = 0
        search(k: 0)
        return solutionsCount
    }
}
