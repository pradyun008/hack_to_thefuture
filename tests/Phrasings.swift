// Ways of asking, with the action wanted and the room wanted (a name, "here", or nil when it doesn't matter).
// `phrasings` tuned the example bank; `heldOut` never did, so it says how well new wordings fare.

let phrasings: [(String, Action, String?)] = [
    // goTo: a verb of going
    ("take me to the kitchen", .goTo, "Kitchen"), ("how do I get to the garage", .goTo, "Garage"),
    ("walk me over to bedroom three", .goTo, "Bedroom 3"), ("I wanna head to the family room", .goTo, "Family room"),
    ("guide me to the laundry room", .goTo, "Laundry room"), ("get me to where the fridge would be", .goTo, "Kitchen"),
    ("can you bring me to the foyer", .goTo, "Foyer"),
    // mention: a room, no verb of going
    ("kitchen please", .mention, "Kitchen"), ("I need the half bath", .mention, "Half bath"),
    ("the garage", .mention, "Garage"), ("laundry room", .mention, "Laundry room"), ("um, the foyer?", .mention, "Foyer"),
    // whereIs
    ("where's the kitchen", .whereIs, "Kitchen"), ("which way is the garage", .whereIs, "Garage"),
    ("where did the laundry room go", .whereIs, "Laundry room"), ("in what direction is the foyer", .whereIs, "Foyer"),
    ("where would I find the living room", .whereIs, "Living room"),
    // howFar
    ("how far is the kitchen", .howFar, "Kitchen"), ("how many steps to the garage", .howFar, "Garage"),
    ("is the foyer far", .howFar, "Foyer"), ("how far away is the living room from me", .howFar, "Living room"),
    ("what's the distance to the laundry room", .howFar, "Laundry room"),
    // nextStep
    ("now what", .nextStep, nil), ("what next", .nextStep, nil), ("ok what do I do now", .nextStep, nil),
    ("where now", .nextStep, nil), ("say that again", .nextStep, nil), ("next direction please", .nextStep, nil),
    // resume
    ("keep going", .resume, nil), ("continue", .resume, nil), ("let's carry on", .resume, nil),
    ("ok I'm ready, go on", .resume, nil), ("resume the directions", .resume, nil),
    // stop
    ("stop", .stop, nil), ("hold on", .stop, nil), ("cancel that", .stop, nil), ("wait a second", .stop, nil),
    ("never mind, stop guiding", .stop, nil),
    // takeBack
    ("take me back", .takeBack, nil), ("go back to where I started", .takeBack, nil), ("bring me back", .takeBack, nil),
    ("return me to the room I was in", .takeBack, nil), ("back to where I was please", .takeBack, nil),
    // whereAmI
    ("where am I", .whereAmI, nil), ("what room is this", .whereAmI, nil), ("where'd I end up", .whereAmI, nil),
    ("what's my location", .whereAmI, nil), ("which room am I standing in", .whereAmI, nil),
    // amIIn
    ("am I in the kitchen", .amIIn, "Kitchen"), ("is this the bathroom", .amIIn, nil),
    ("is this the garage", .amIIn, "Garage"), ("am I in the foyer right now", .amIIn, "Foyer"),
    ("did I make it to the laundry room", .amIIn, "Laundry room"),
    // aroundMe
    ("what's around me", .aroundMe, nil), ("what's near me", .aroundMe, nil), ("anything close by", .aroundMe, nil),
    ("what's nearby", .aroundMe, nil), ("what can I find near here", .aroundMe, nil),
    // whatsAhead
    ("what's in front of me", .whatsAhead, nil), ("what am I facing", .whatsAhead, nil),
    ("what's straight ahead", .whatsAhead, nil), ("is there something ahead of me", .whatsAhead, nil),
    ("what will I hit if I walk forward", .whatsAhead, nil),
    // walls
    ("how close is the wall", .walls, nil), ("where are the walls", .walls, nil), ("am I near a wall", .walls, nil),
    ("how far are the walls around me", .walls, nil), ("walls", .walls, nil),
    // whichFloor
    ("what floor am I on", .whichFloor, nil), ("am I upstairs", .whichFloor, nil), ("which level is this", .whichFloor, nil),
    ("am I on the ground floor", .whichFloor, nil), ("what storey am I on", .whichFloor, nil),
    // layout
    ("describe the room around me", .layout, nil), ("how is this room laid out", .layout, nil),
    ("give me the layout around me", .layout, nil), ("what's the room around me like, where are the doors", .layout, nil),
    ("lay out this room for me", .layout, nil),
    // oneSide
    ("what's on my left", .oneSide, nil), ("what's behind me", .oneSide, nil), ("what's to my right", .oneSide, nil),
    ("anything on my right side", .oneSide, nil), ("what is behind my back", .oneSide, nil),
    // everything
    ("where's everything from here", .everything, nil), ("which way are the bedrooms", .everything, nil),
    ("give me a sense of where all the rooms are", .everything, nil), ("where are the bathrooms from here", .everything, nil),
    ("what direction is everything", .everything, nil),
    // describeRoom
    ("what's this room like", .describeRoom, "here"), ("tell me about the kitchen", .describeRoom, "Kitchen"),
    ("describe the garage", .describeRoom, "Garage"), ("what's in this room", .describeRoom, "here"),
    ("tell me about this room", .describeRoom, "here"),
    // roomSize
    ("how big is the kitchen", .roomSize, "Kitchen"), ("how big is this room", .roomSize, "here"),
    ("what size is the garage", .roomSize, "Garage"), ("is the foyer large", .roomSize, "Foyer"),
    ("how many square feet is the living room", .roomSize, "Living room"),
    // windows
    ("does this room have windows", .windows, "here"), ("how many windows in bedroom two", .windows, "Bedroom 2"),
    ("are there windows in the kitchen", .windows, "Kitchen"), ("any windows here", .windows, "here"),
    ("does the garage have a window", .windows, "Garage"),
    // feature
    ("is there a fireplace", .feature, nil), ("where's the fireplace", .feature, nil),
    ("does the house have a fireplace", .feature, nil), ("is there a kitchen island", .feature, nil),
    ("where can I find the fireplace", .feature, nil),
    // routeBetween
    ("how do you get from the kitchen to the garage", .routeBetween, "Garage"),
    ("what's the way from the garage to the foyer", .routeBetween, "Foyer"),
    ("how would I walk from the living room to the kitchen", .routeBetween, "Kitchen"),
    ("what's the route between the foyer and the laundry room", .routeBetween, "Laundry room"),
    ("going from the family room, how do I reach the garage", .routeBetween, "Garage"),
    // doorsOutside
    ("is there a back door", .doorsOutside, nil), ("how many ways out of the house are there", .doorsOutside, nil),
    ("what doors lead outside", .doorsOutside, nil), ("how many exterior doors", .doorsOutside, nil),
    ("which doors go outside", .doorsOutside, nil),
    // stairs
    ("where are the stairs", .stairs, nil), ("how do I get upstairs", .stairs, nil), ("where's the staircase", .stairs, nil),
    ("how do I go up a floor", .stairs, nil), ("where can I go downstairs", .stairs, nil),
    // aboutHouse
    ("what house is this", .aboutHouse, nil), ("how big is the house", .aboutHouse, nil),
    ("what's the address", .aboutHouse, nil), ("when was the house built", .aboutHouse, nil),
    ("give me a summary of the house", .aboutHouse, nil),
    // roomCount
    ("how many bathrooms", .roomCount, nil), ("how many bedrooms are there", .roomCount, nil),
    ("how many closets does it have", .roomCount, nil), ("count the bedrooms", .roomCount, nil),
    ("number of bathrooms", .roomCount, nil),
    // roomFloor
    ("is the laundry upstairs", .roomFloor, "Laundry room"), ("what floor is the kitchen on", .roomFloor, "Kitchen"),
    ("is bedroom 2 downstairs", .roomFloor, "Bedroom 2"), ("which floor has the garage", .roomFloor, "Garage"),
    ("is the primary bedroom on the second floor", .roomFloor, "Primary bedroom"),
    // connects
    ("what's next to the kitchen", .connects, "Kitchen"), ("what rooms connect to the foyer", .connects, "Foyer"),
    ("what's beside the garage", .connects, "Garage"), ("which rooms open off the family room", .connects, "Family room"),
    ("what's next door to the laundry room", .connects, "Laundry room"),
    // houseQuestion
    ("what's the house like", .houseQuestion, nil), ("is it a good house for a family", .houseQuestion, nil),
    ("is this house accessible", .houseQuestion, nil), ("what's special about this house", .houseQuestion, nil),
    ("would this house suit someone who works from home", .houseQuestion, nil),
    // unknown
    ("what's the weather", .unknown, nil), ("play some music", .unknown, nil), ("what time is it", .unknown, nil),
    ("tell me a joke", .unknown, nil), ("call my mom", .unknown, nil),
]

let heldOut: [(String, Action, String?)] = [
    ("could you take me over to the dining area", .goTo, nil), ("I'd like to visit the living room", .goTo, nil),
    ("steer me to the half bath", .goTo, nil), ("let's head to the garage", .goTo, nil),
    ("dining area", .mention, nil), ("the bathroom please", .mention, nil),
    ("where exactly is the laundry room", .whereIs, nil), ("point me to the kitchen", .whereIs, nil),
    ("how long a walk is it to the garage", .howFar, nil), ("is the dining area close", .howFar, nil),
    ("what's the next move", .nextStep, nil), ("okay, and now", .nextStep, nil), ("repeat the last direction", .nextStep, nil),
    ("go ahead and continue", .resume, nil), ("let's pick up where we left off", .resume, nil),
    ("stop talking", .stop, nil), ("pause for a moment", .stop, nil), ("hang on a sec", .stop, nil),
    ("bring me back to where we began", .takeBack, nil), ("I want to go back", .takeBack, nil),
    ("which room have I walked into", .whereAmI, nil), ("tell me my current room", .whereAmI, nil),
    ("is this the kitchen I'm in", .amIIn, nil), ("have I reached the garage yet", .amIIn, nil),
    ("what's close to me right now", .aroundMe, nil), ("what's in my immediate surroundings", .aroundMe, nil),
    ("is there anything right in front of me", .whatsAhead, nil), ("what's before me", .whatsAhead, nil),
    ("how near am I to a wall", .walls, nil), ("am I about to hit a wall", .walls, nil),
    ("is this the upper floor", .whichFloor, nil), ("which level am I standing on", .whichFloor, nil),
    ("paint me a picture of this room around me", .layout, nil), ("what surrounds me in this room on every side", .layout, nil),
    ("is anything to my left", .oneSide, nil), ("what lies behind me", .oneSide, nil),
    ("where are the other rooms relative to me", .everything, nil), ("which direction are the bathrooms", .everything, nil),
    ("what's the dining area like", .describeRoom, nil), ("give me a description of the garage", .describeRoom, nil),
    ("how spacious is the living room", .roomSize, nil), ("what are the measurements of this room", .roomSize, nil),
    ("how many windows does the living room have", .windows, nil), ("is there a window in here", .windows, nil),
    ("does this place have a fireplace", .feature, nil), ("is there an island in the kitchen", .feature, nil),
    ("what's the path from the garage to the kitchen", .routeBetween, nil), ("walking from the foyer, how do I get to the den", .routeBetween, nil),
    ("can I get outside through a back door", .doorsOutside, nil), ("which doors open to the outside", .doorsOutside, nil),
    ("where do I go to get upstairs", .stairs, nil), ("where's the staircase located", .stairs, nil),
    ("what year was this place built", .aboutHouse, nil), ("tell me about this house overall", .aboutHouse, nil),
    ("how many full baths", .roomCount, nil), ("how many bedrooms does this place have", .roomCount, nil),
    ("is the primary bedroom upstairs", .roomFloor, nil), ("what level is the laundry on", .roomFloor, nil),
    ("what's on either side of the kitchen", .connects, nil), ("what rooms touch the living room", .connects, nil),
    ("is this house good for someone in a wheelchair", .houseQuestion, nil), ("is it a cozy house", .houseQuestion, nil),
    ("order me a pizza", .unknown, nil), ("what's two plus two", .unknown, nil),
]
