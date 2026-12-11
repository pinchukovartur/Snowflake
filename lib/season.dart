/// What the window looks out on, and so how the game is dressed: set by hand
/// for each release, winter for the Christmas one. Winter lays snow on the
/// window's bars and on the buttons (see [Btn]).
enum Season { autumn, winter }

const season = Season.winter;

/// The view out of the window this season (see [season]): a snowy plain under
/// the northern lights in winter, a sunny sky with a maple in leaf in autumn.
const outsideView = season == Season.winter ? 'assets/Winter_Window_Bg.png' : 'assets/Autumn_Window_Bg.png';
