import Foundation

/// What someone asked, before any room is worked out. The model or the
/// keyword matcher picks the action; the room words are resolved by `Rooms`.
/// Grouped as in the design: about me (route, landmark, survey), then about
/// the house.
enum Action: String, CaseIterable {
    // Route, about me
    case goTo, mention, whereIs, howFar, nearestDoor, waysOut, frontDoor
    case nextStep, howMuchFurther, onTrack, whereGoing, stop, resume, takeBack
    // Landmark, about me
    case whereAmI, amIIn, aroundMe, whatsAhead, walls, whichFloor
    // Survey, about me
    case layout, oneSide, everything
    // About the house
    case describeRoom, tellMore, roomSize, floorSurface, windows, feature, roomType
    case routeBetween, distanceBetween, doorsOutside, stairs
    case aboutHouse, floors, roomCount, roomFloor, connects, houseQuestion
    // Other
    case tour, listRooms, unknown
}

struct Intent: Equatable {
    var action: Action
    /// Room words as heard or as the model gave them: "the bedroom",
    /// "Bedroom 2", "here". Nil when no room was named.
    var room: String? = nil
    /// The second room, for a route or distance between two rooms.
    var otherRoom: String? = nil
    /// A kind of room ("bathroom"), a thing ("fireplace"), a side ("left"),
    /// or "upstairs"/"downstairs".
    var detail: String? = nil
}
