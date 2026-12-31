/// The pictures of a section in the file, to detect a change by another program.
struct TypePictures: Equatable {
    let day: XpmBlock?
    let night: XpmBlock?

    init(_ section: TypSection?) {
        day = section?.dayXpm ?? section?.xpm
        night = section?.nightXpm
    }
}
