import FinalKit

extension Project {
    /// A pick as the model list names it ("GPT-6 Luna · High"), else as the pick reads.
    func label(_ pick: String) -> String {
        let (series, level) = splitLevel(pick)
        guard let m = models.first(where: { $0.series == series }) else { return modelLabel(pick) }
        return level.isEmpty ? m.name : m.name + " · " + levelLabel(level)
    }

    /// A chat's model as the list names it: its pick, else the model it ran on.
    func label(_ c: Chat) -> String { label(c.pick.isEmpty ? c.model : c.pick) }
}
