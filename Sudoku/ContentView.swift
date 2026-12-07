//
//  ContentView.swift
//  Sudoku
//
//  Created by zZ on 2025/9/29.
//

import SwiftUI
import GoogleMobileAds

// Difficulty levels
enum Difficulty: String, CaseIterable, Identifiable, Codable {
    case easy // = "简单"
    case medium // = "中等"
    case hard // = "困难"
    case expert // = "专家"

    var id: String { rawValue }

    // number of cells to remove (approximate)
    var removeCount: Int {
        switch self {
        case .easy: return 36
        case .medium: return 46
        case .hard: return 54
        case .expert: return 60
        }
    }
    
    var maxErrors: Int {
        switch self {
        case .easy: return 10
        case .medium: return 5
        case .hard: return 4
        case .expert: return 3
        }
    }
    
    var leaderboardID: String {
        switch self {
        case .easy: return "sudoku_fastest_easy"
        case .medium: return "sudoku_fastest_medium"
        case .hard: return "sudoku_fastest_hard"
        case .expert: return "sudoku_fastest_expert"
        }
    }
}

// Board model
class SudokuBoard: ObservableObject {
    @Published var cells: [Int] // 0 means empty
    @Published var given: [Bool]
    @Published var errors: Int = 0
    @Published var hints: Int = 1
    @Published var pencilMarks: [[Int]]
    @Published var isLoading = false // 0 means empty
    @Published var selected: Int? = nil

    @Published var elapsed: Int = 0
    @Published private var timer: Timer? = nil

    var solution: [Int]
    var maxErrors: Int
    
    /// need call newGame(difficulty:) by self
    init() {
        self.cells = Array(repeating: 0, count: 81)
        self.given = Array(repeating: false, count: 81)
        self.solution = Array(repeating: 0, count: 81)
        self.maxErrors = 3
        self.pencilMarks = Array(repeating: [], count: 81)
    }
    
    convenience init(difficulty: Difficulty) {
        self.init()
        newGame(difficulty: difficulty)
    }

    func index(row: Int, col: Int) -> Int { row * 9 + col }

    func newGame(difficulty: Difficulty) {
        guard !isLoading else { return }
        stopTimer()
        isLoading = true
        DispatchQueue.global(qos: .userInitiated).async {
            var full = Array(repeating: 0, count: 81)
            _ = SudokuGenerator.fill(&full)
            self.solution = full
            self.maxErrors = difficulty.maxErrors

            var puzzle = full
            SudokuGenerator.removeCells(&puzzle, removeCount: difficulty.removeCount, original: full)

            DispatchQueue.main.async {
                self.isLoading = false
                self.errors = 0
                self.hints = 1
                self.pencilMarks = Array(repeating: [], count: 81)
                self.cells = puzzle
                self.given = puzzle.map { $0 != 0 }
                a: for i in 0..<9 {
                    for j in 0..<9 {
                        let idx = j * 9 + i
                        if puzzle[idx] == 0 {
                            self.selected = idx
                            break a
                        }
                    }
                }
                self.startTimer()
            }
        }
    }
    
    func place(number: Int, at index: Int, pencil: Bool = false) -> Bool {
        guard !given[index] else { return false }
        if pencil {
            if pencilMarks[index].contains(number) {
                pencilMarks[index].removeAll { $0 == number }
            } else {
                pencilMarks[index].append(number)
                pencilMarks[index].sort()
            }
            return true
        } else {
            defer {
                if isCompleted {
                    stopTimer()
                }
            }
            if cells[index] != 0 {
                return true
            } else if solution[index] == number {
                cells[index] = number
                pencilMarks[index] = []
                if cells.count(where: { $0 == number }) == 9 {
                    for item in pencilMarks.enumerated() {
                        if let i = item.element.firstIndex(where: { $0 == number }) {
                            pencilMarks[item.offset].remove(at: i)
                        }
                    }
                } else {
                    let row = index / 9
                    let col = index % 9
                    var index = 0
                    for i in 0..<9 {
                        index = row * 9 + i
                        if pencilMarks[index].contains(number) {
                            pencilMarks[index].removeAll { $0 == number }
                        }
                        index = col + 9 * i
                        if pencilMarks[index].contains(number) {
                            pencilMarks[index].removeAll { $0 == number }
                        }
                    }
                    let f = (row / 3) * 27 + (col / 3) * 3
                    for r in 0..<3 {
                        for c in 0..<3 {
                            index = f + r * 9 + c
                            if pencilMarks[index].contains(number) {
                                pencilMarks[index].removeAll { $0 == number }
                            }
                        }
                    }
                }
                return true
            } else {
                errors += 1
                return false
            }
        }
    }
    
    var isFailed: Bool { errors >= maxErrors }
    var isCompleted: Bool { cells == solution }

    func isGiven(at index: Int) -> Bool { given[index] }
    var uncompletedCell: Bool {
        if let idx = selected, !isGiven(at: idx), cells[idx] == 0 {
            return true
        }
        return false
    }

    func set(value: Int?, at index: Int) {
        guard !isGiven(at: index) else { return }
        cells[index] = value ?? 0
    }

    func check() -> Bool {
        for i in 0..<81 {
            if cells[i] != solution[i] { return false }
        }
        return true
    }

    func hint() {
        if let idx = selected, !isGiven(at: idx) {
            cells[idx] = solution[idx]
        }
    }

    func solve() {
        cells = solution
    }
    
    func erase() {
        if let idx = selected, !isGiven(at: idx) {
            pencilMarks[idx] = []
        }
    }
    
    func redo() {
        stopTimer()
        given.enumerated().forEach {
            if !$0.element {
                set(value: nil, at: $0.offset)
            }
        }
        pencilMarks = Array(repeating: [], count: 81)
        errors = 0
        hints = 1
        startTimer()
    }
    
    private func startTimer() {
        elapsed = 0
        timer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { [weak self] _ in
            self?.elapsed += 1
        }
    }
    
    private func stopTimer() {
        timer?.invalidate()
        timer = nil
    }
    
    func pause() {
        timer?.fireDate = .distantFuture
    }
    
    func resume() {
        timer?.fireDate = .now
    }
}

// Generator & Solver utilities
struct SudokuGenerator {
    static func fill(_ board: inout [Int]) -> Bool {
        if !board.contains(0) { return true }

        var bestIndex: Int? = nil
        var bestCandidates: [Int] = []

        for i in 0..<81 where board[i] == 0 {
            let row = i / 9
            let col = i % 9
            var candidates: [Int] = []
            for n in 1...9 {
                if isValid(board, row: row, col: col, val: n) {
                    candidates.append(n)
                }
            }
            if candidates.isEmpty { return false }
            if bestIndex == nil || candidates.count < bestCandidates.count {
                bestIndex = i
                bestCandidates = candidates
                if bestCandidates.count == 1 { break }
            }
        }

        guard let pos = bestIndex else { return true }

        var nums = bestCandidates
        nums.shuffle()
        for n in nums {
            board[pos] = n
            if fill(&board) { return true }
            board[pos] = 0
        }

        return false
    }

    static func isValid(_ board: [Int], row: Int, col: Int, val: Int) -> Bool {
        for c in 0..<9 {
            if board[row*9 + c] == val { return false }
        }
        for r in 0..<9 {
            if board[r*9 + col] == val { return false }
        }
        let br = (row/3)*3, bc = (col/3)*3
        for r in br..<(br+3) {
            for c in bc..<(bc+3) {
                if board[r*9 + c] == val { return false }
            }
        }
        return true
    }

    static func removeCells(_ board: inout [Int], removeCount: Int, original: [Int]) {
        var positions = Array(0..<81)
        positions.shuffle()
        var removed = 0
        for pos in positions {
            if removed >= removeCount { break }
            if board[pos] == 0 { continue }
            let backup = board[pos]
            board[pos] = 0

//            var boardCopy = board
//            let count = Solver.countSolutions(&boardCopy, limit: 2)
            let solver = DLXSolver.buildMatrix(board: board)
            let count = solver.solve(limit: 2)
            if count != 1 {
                board[pos] = backup
            } else {
                removed += 1
            }
        }
    }
}

struct Solver {
    static func solve(_ board: inout [Int]) -> Bool {
        if let idx = board.firstIndex(of: 0) {
            let row = idx / 9
            let col = idx % 9
            for n in 1...9 {
                if SudokuGenerator.isValid(board, row: row, col: col, val: n) {
                    board[idx] = n
                    if solve(&board) { return true }
                    board[idx] = 0
                }
            }
            return false
        } else {
            return true
        }
    }

    static func countSolutions(_ board: inout [Int], limit: Int) -> Int {
        var count = 0
        _ = backtrackCount(&board, &count, limit)
        return count
    }

    private static func backtrackCount(_ board: inout [Int], _ count: inout Int, _ limit: Int) -> Bool {
        if count >= limit { return true }
        if let idx = board.firstIndex(of: 0) {
            let row = idx / 9
            let col = idx % 9
            for n in 1...9 {
                if SudokuGenerator.isValid(board, row: row, col: col, val: n) {
                    board[idx] = n
                    _ = backtrackCount(&board, &count, limit)
                    board[idx] = 0
                    if count >= limit { return true }
                }
            }
            return false
        } else {
            count += 1
            return false
        }
    }
}

// MARK: - SwiftUI Views

struct ContentView: View {
    @StateObject var board: SudokuBoard = SudokuBoard()
    @AppStorage("difficulty") private var difficulty: Difficulty = .easy
    @UserDefault("records", defaultValue: [:]) private static var records: [Difficulty: Int]
    @State private var showAlert = false
    @State private var backFromHintAd = false
    @State private var showHintAlert = false
    @State private var showSheet = false
    @State private var message = ""
    @State private var pencilMode: Bool = false
    @State private var width: CGFloat = .infinity

    @State private var isMenuItemDisabled = true
    @State private var isPrivacyOptionsButtonDisabled = true

    @State private var bestTime: Int?
    
    private let interstitialViewModel = InterstitialViewModel()
    @StateObject private var viewModel = RewardedInterstitialViewModel()

    var body: some View {
        NavigationView {
            ZStack {
                VStack(spacing: 12) {
                    HStack(alignment: .firstTextBaseline) {
                        //                    Picker("difficulty", selection: $difficulty) {
                        //                        ForEach(Difficulty.allCases) { d in
                        //                            Text(d.rawValue).tag(d)
                        //                        }
                        //                    }
                        //                    .pickerStyle(SegmentedPickerStyle())
                        //                    .onChange(of: difficulty) { old, newDiff in
                        //                        board.newGame(difficulty: difficulty)
                        //                    }
                        Text("\(difficulty.rawValue.capitalized)".tr)
                            .font(.system(size: designFontSize(25)))
                            .bold()
                        
                        if let bestTime = bestTime {
                            Text("\("record".tr)：\(formatTime(bestTime))")
                                .font(Consts.isPhone ? .caption : .body)
                                .foregroundColor(.secondary)
                        }
                        
                        Spacer()
                        
                        Button("New Game".tr) {
                            showSheet = true
                            //                        board.newGame(difficulty: difficulty)
                        }
                        .font(.system(size: designFontSize(16)))
                        .padding(.leading, 8)
                        .actionSheet(isPresented: $showSheet) {
                            ActionSheet(title: Text("Your current game progress will be lost.".tr),
                                        buttons:
                                            Difficulty.allCases.map({ item in
                                    .default(Text("\(item.rawValue.capitalized)".tr)) {
                                        if !board.isLoading {
                                            difficulty = item
                                            board.newGame(difficulty: item)
                                        }
                                    }
                            }) +
                                        [
                                            .default(Text("Restart this round".tr)) {
                                                board.redo()
                                            },
                                            .cancel()
                                        ])
                        }
                    }
                    .frame(width: width)
                    .padding()
                    
                    SudokuGridView(board: board, selected: $board.selected)
                        .background(
                            GeometryReader { geo in
                                Color.clear.onChange(of: geo.size.width) { newValue in
                                    width = newValue
                                }.onAppear {
                                    width = geo.size.width
                                }
                            }
                        )
                        .padding(.horizontal)

                    HStack {
                        Text("\(formatTime(board.elapsed))")
                            .font(.system(size: designFontSize(20), weight: .bold))
                            .minimumScaleFactor(Consts.isPhone ? 1 : 0.5)
                            .lineLimit(1)
                            .padding([.vertical, .trailing])
                        
                        Spacer()
                        
                        if board.isFailed {
                            Text("This round failed".tr)
                                .font(.system(size: designFontSize(20)))
                                .minimumScaleFactor(0.5)
                                .lineLimit(1)
                                .foregroundColor(.gray)
                        } else {
                            HStack(spacing: 2) {
                                Image(systemName: "xmark.circle")
                                    .font(.title)
                                Text("\(board.maxErrors - board.errors)")
                                    .font(.system(size: designFontSize(20)))
                                    .minimumScaleFactor(Consts.isPhone ? 1 : 0.5)
                                    .lineLimit(1)

                            }
                            .font(.system(size: designFontSize(20)))
                            .foregroundColor(board.errors > 0 ? .red : .gray)
                        }
                        
                        Button(action: {
                            // 触发提示逻辑
                            if board.uncompletedCell {
                                if board.hints > 0 {
                                    board.hints -= 1
                                    board.hint()
                                } else {
                                    if viewModel.needLoadAd {
                                        Task {
                                            await viewModel.loadAd()
                                        }
                                    }
                                    showHintAlert = true
                                }
                            }
                        }) {
                            ZStack(alignment: .topTrailing) {
                                Image(systemName: "lightbulb.fill")
                                    .font(.title2)
                                    .foregroundColor(board.hints > 0 ? .yellow : .gray)
                                
                                if board.hints > 0 {
                                    Text("\(board.hints)")
                                        .font(.caption2)
                                        .foregroundColor(.white)
                                        .padding(5)
                                        .background(Circle().fill(Color.red))
                                        .overlay(
                                            Circle().stroke(Color.white, lineWidth: 2) // 白色边框
                                        )
                                        .offset(x: 8, y: -8) // 角标位置
                                }
                            }
                        }
                        .padding(.horizontal)
                        .alert(isPresented: $showHintAlert) {
                            Alert(title: Text("Watch an ad to get 1 hint for this round.".tr), message: Text(message), primaryButton: .default(Text("Cancel".tr)), secondaryButton: .default(Text("OK".tr), action: {
                                backFromHintAd = true
                                if viewModel.canShowAd() {
                                    viewModel.showAd()
                                } else {
                                    viewModel.autoShow = true
                                    if !viewModel.isLoading {
                                        Task {
                                            await viewModel.loadAd()
                                        }
                                    }
                                }
                            }))
                        }
                        
                        Button(action: {
                            pencilMode.toggle()
                        }) {
                            Image(systemName: "pencil")
                                .font(.title)
                                .foregroundColor(pencilMode ? .blue : .gray) // 选中状态高亮
                        }
                        .padding([.vertical, .leading])
                    }
                    .frame(width: width, height: width / 9)
//                    .frame(maxWidth: width)
                    
                    NumberPadView { n in
                        if let s = board.selected, !board.isGiven(at: s) {
                            let ok = board.place(number: n, at: s, pencil: pencilMode)
                            if !ok && !pencilMode {
//                            message = "错误！还可以错 \(board.maxErrors - board.errors) 次"
                            }
                            if board.isCompleted {
                                message = "Congratulations!!!".tr
                                if !board.isFailed {
                                    if bestTime == nil {
                                        bestTime = board.elapsed
                                        ContentView.records[difficulty] = board.elapsed
                                    } else if let old = bestTime, old > board.elapsed {
                                        bestTime = board.elapsed
                                        ContentView.records[difficulty] = board.elapsed
                                    }
                                    GameCenterManager.shared.reportScore(board.elapsed, leaderboardID: difficulty.leaderboardID)
                                }
                                showAlert = true
                            }
                        }
                    } onHint: {
                        if board.uncompletedCell {
                            board.hint()
                        }
                    } onSolve: {
                        board.solve()
                    } onErase: {
                        board.erase()
                    } disabled: { n in
                        board.cells.count(where: { $0 == n }) == 9
                    }
                    .padding(.horizontal)
                    .frame(width: width, height: width / 9)
                    .padding([.horizontal, .bottom])
                    .alert(isPresented: $showAlert) {
                        Alert(title: Text("Completed".tr), message: Text(message), dismissButton: .default(Text("OK".tr), action: {
                            interstitialViewModel.showAd()
                            board.newGame(difficulty: difficulty)
                            Task {
                                await interstitialViewModel.loadAd()
                            }
                        }))
                    }
                    
//                    let adSize = currentOrientationAnchoredAdaptiveBanner(width: 375)
//                    BannerViewContainer(adSize)
//                      .frame(width: adSize.size.width, height: adSize.size.height)
                }
//                .frame(maxWidth: width)
                .disabled(board.isLoading)
                .navigationTitle("SudokuSSS")
                .navigationBarItems(trailing: HStack {
                    #if DEBUG
                    Button {
                        GameCenterManager.shared.showLeaderboard(difficulty.leaderboardID)
                    } label: {
                        Image(systemName: "trophy.fill")
                            .foregroundColor(.yellow)
                            .font(.title2)
                    }
                    #else
                    if GameCenterManager.shared.isAuthenticated {
                        Button {
                            GameCenterManager.shared.showLeaderboard(difficulty.leaderboardID)
                        } label: {
                            Image(systemName: "trophy.fill")
                                .foregroundColor(.yellow)
                                .font(.title2)
                        }
                    }
                    #endif
                })
                
                if board.isLoading {
                    Color(.lightGray)
                        .opacity(0.3)
                        .ignoresSafeArea()
                    Text("Loading...".tr)
//                        .padding(.bottom)
                }
                
                if viewModel.isLoading && viewModel.autoShow {
                    Color(.lightGray)
                        .opacity(0.3)
                        .ignoresSafeArea()
                    Text("Loading...".tr)
                }
            }
        }
        .navigationViewStyle(StackNavigationViewStyle())
        .onAppear {
            if backFromHintAd {
                backFromHintAd = false
                return
            }
            bestTime =                                         ContentView.records[difficulty]
            board.newGame(difficulty: difficulty)
            GameCenterManager.shared.authenticateUser()
            GoogleMobileAdsConsentManager.shared.gatherConsent { consentError in
              if let consentError {
                // Consent gathering failed.
                print("Error: \(consentError.localizedDescription)")
              }

              // Check if you can request ads in `startGoogleMobileAdsSDK` before initializing the
              // Google Mobile Ads SDK.
              GoogleMobileAdsConsentManager.shared.startGoogleMobileAdsSDK()
              // Update the state of the menu items and privacy options button.
              isMenuItemDisabled = !GoogleMobileAdsConsentManager.shared.canRequestAds
              isPrivacyOptionsButtonDisabled = !GoogleMobileAdsConsentManager.shared
                .isPrivacyOptionsRequired
            }

            // This sample attempts to load ads using consent obtained in the previous session.
            GoogleMobileAdsConsentManager.shared.startGoogleMobileAdsSDK()
            Task {
                await interstitialViewModel.loadAd()
            }
            Task {
                await viewModel.loadAd()
            }
        }
        .onReceive(viewModel.$coins) { hints in
            if hints > 0 {
                board.hints += hints
            }
        }
        .onReceive(GameCenterManager.shared.$isOpen) { newValue in
            if newValue {
                board.pause()
            } else {
                board.resume()
            }
        }
        .onChange(of: difficulty) { newValue in
            bestTime =                                         ContentView.records[difficulty]
            loadBestScore()
        }
        .onReceive(GameCenterManager.shared.$isAuthenticated) { newValue in
            if newValue {
                loadBestScore()
            }
        }
        .onReceive(viewModel.$isLoading) { _ in
            if !viewModel.isLoading, viewModel.autoShow {
                viewModel.autoShow = false
                if viewModel.canShowAd() {
                    viewModel.showAd()
                }
            }
        }
    }
    
    private func loadBestScore() {
        GameCenterManager.shared.loadBestScore(for: difficulty.leaderboardID) { score in
            if let score = score {
                DispatchQueue.main.async {
                    if let bestTime = self.bestTime, bestTime < score {
                        GameCenterManager.shared.reportScore(bestTime, leaderboardID: difficulty.leaderboardID)
                    } else {
                        self.bestTime = score
                        ContentView.records[difficulty] = score
                    }
                }
            }
        }
    }
    
    private func formatTime(_ seconds: Int) -> String {
        let m = seconds / 60
        let s = seconds % 60
        return String(format: "%02d:%02d", m, s)
    }
}

struct SudokuGridView: View {
    @ObservedObject var board: SudokuBoard
    @Binding var selected: Int?

    var body: some View {
        GeometryReader { geo in
            let size = min(geo.size.width, geo.size.height)
            let cellSize = size / 9.0

            ZStack {
                VStack(spacing: 0) {
                    ForEach(0..<9, id: \.self) { row in
                        HStack(spacing: 0) {
                            ForEach(0..<9, id: \.self) { col in
                                let idx = row * 9 + col
                                let isSameRow = selected.map { $0 / 9 == row } ?? false
                                let isSameCol = selected.map { $0 % 9 == col } ?? false
                                let isSameNumber = selected != nil && board.cells[selected!] != 0 && board.cells[selected!] == board.cells[idx]
                                let number = selected != nil ? board.cells[selected!] : 0
                                CellView(value: board.cells[idx],
                                         isGiven: board.given[idx],
                                         isSelected: selected == idx,
                                         isHighlighted: isSameRow || isSameCol,
                                         isSameNumber: isSameNumber,
                                         pencilMarks: board.pencilMarks[idx],
                                         number: number)
                                .frame(width: cellSize, height: cellSize)
                                .contentShape(Rectangle())
                                .onTapGesture { selected = idx }
                            }
                        }
                    }
                }
                .frame(width: size, height: size)
                .cornerRadius(8)
//                .shadow(radius: 2)
                
                // draw 10x10 grid lines
                ForEach(0...9, id: \.self) { i in
                    Path { path in
                        let pos = CGFloat(i) * cellSize
                        path.move(to: CGPoint(x: pos, y: 0))
                        path.addLine(to: CGPoint(x: pos, y: size))
                    }
                    .stroke(Color(.label), lineWidth: (i % 3 == 0 ? 2 : 0.5))

                    Path { path in
                        let pos = CGFloat(i) * cellSize
                        path.move(to: CGPoint(x: 0, y: pos))
                        path.addLine(to: CGPoint(x: size, y: pos))
                    }
                    .stroke(Color(.label), lineWidth: (i % 3 == 0 ? 2 : 0.5))
                }
            }
        }
        .aspectRatio(1, contentMode: .fit)
    }
}

struct CellView: View {
    let value: Int
    let isGiven: Bool
    let isSelected: Bool
    let isHighlighted: Bool
    let isSameNumber: Bool
    let pencilMarks: [Int]
    let number: Int

    var body: some View {
        ZStack {
            if isSameNumber {
                Color.green.opacity(0.3)
            } else if isSelected {
                Color.blue.opacity(0.3)
            } else if isHighlighted {
                Color.yellow.opacity(0.2)
            } else {
                Color(.systemBackground)
            }

            if value != 0 {
                Text("\(value)")
                    .font(.system(size: designFontSize(20), weight: isGiven ? .bold : .regular))
                    .foregroundColor(isGiven ? Color(.label) : .blue)
                    .minimumScaleFactor(0.5)
            } else if !pencilMarks.isEmpty {
                VStack(spacing: 0) {
                    ForEach(0..<3, id: \.self) { row in
                        HStack(spacing: 0) {
                            ForEach(0..<3, id: \.self) { col in
                                let num = row*3+col+1
                                let contain = pencilMarks.contains(num)
                                ZStack {
                                    Color.clear
                                    if contain && num == number {
                                        Color(.systemBackground)
                                        Color.green.opacity(0.3)
                                    }
                                }
                                .overlay {
                                    Text(contain ? "\(num)" : " ")
                                        .font(.system(size: designFontSize(8)))
                                        .minimumScaleFactor(0.5)
                                }
                                .cornerRadius(2)
                                .padding(1)
                            }
                        }
                    }
                }
            }
        }
        .border(Color.black.opacity(0.1), width: 0.5)
    }
}

struct NumberPadView: View {
    var onNumber: (Int) -> Void
    var onHint: () -> Void
    var onSolve: () -> Void
    var onErase: () -> Void
    var disabled: (Int) -> Bool
    @State var width: CGFloat = 50

    init(onNumber: @escaping (Int) -> Void,
         onHint: @escaping () -> Void = {},
         onSolve: @escaping () -> Void = {},
         onErase: @escaping () -> Void = {},
         disabled: @escaping (Int) -> Bool = { _ in false }) {
        self.onNumber = onNumber
        self.onHint = onHint
        self.onSolve = onSolve
        self.onErase = onErase
        self.disabled = disabled
    }

    var body: some View {
        VStack(spacing: 8) {
            HStack(spacing: 8) {
                ForEach(1...9, id: \.self) { n in
                    GeometryReader { geo in
                        Button(action: { onNumber(n) }) {
                            Text("\(n)")
                                .font(.system(size: geo.size.width * 0.5, weight: .bold))
                                .frame(width: geo.size.width, height: geo.size.width) // 宽高相等
                                .background(RoundedRectangle(cornerRadius: 6).stroke())
                        }.disabled(disabled(n))
                    }
                    .aspectRatio(1, contentMode: .fit)
                }
            }

//            HStack(spacing: 12) {
//                Button("擦除") { onErase() }
//                Button("提示") { onHint() }
//                Button("解答") { onSolve() }
//            }
        }
    }
}

#Preview {
    ContentView()
}

