/// Sentences to read aloud while recording. They cover a wide mix of English sounds,
/// which gives the cloning model more to learn from than casual speech.
enum RecordingPrompts {
    static let all: [String] = [
        "The quick brown fox jumps over the lazy dog while the farmer watches from the porch.",
        "On Saturday morning we packed sandwiches, a thermos of tea, and drove up to the lake.",
        "Could you please check whether the blue umbrella is still hanging behind the kitchen door?",
        "Thirty-three thousand people cheered as the final whistle echoed around the stadium.",
        "She sells handmade jewelry at the market, and every piece has a little story behind it.",
        "If the train is late again, I'll just walk home through the park and enjoy the evening.",
        "My grandmother always said that patience and a good pot of soup can fix almost anything.",
        "Wow, that was amazing! I honestly didn't think we would finish the puzzle tonight.",
        "Turn left at the old church, go past the bakery, and the library is on your right.",
        "The engineer explained, very calmly, why the bridge needed new steel cables this year.",
        "Happy birthday! I hope your day is full of laughter, music, and far too much cake.",
        "Rain tapped gently against the window as the children fell asleep one by one.",
    ]

    static func random(excluding current: String? = nil) -> String {
        all.filter { $0 != current }.randomElement() ?? all[0]
    }
}
