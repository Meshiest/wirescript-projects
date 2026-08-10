@fold @layout("code")

@left in pointZone: zone
@left in pointName: string

mod getInZone() -> (numRed: int, numBlue: int) {
  on ServerUptime() {
    var players: character[]
    players.fillFromZonePlayers(pointZone, "red")
    out numRed = players.length()
    players.fillFromZonePlayers(pointZone, "blue")
    out numBlue = players.length()
  }
}
let { numRed, numBlue } = getInZone()

var capTeam = ""
var pointTeam = ""
var teamLookup: Map<string, string> = {
  "red" => "f00",
  "blue" => "00f",
  "" => "fff",
}

let progress = "||||||||||||||||||||||||||||||"
let progLen = progress.Length()

let init = ReadBrickGrid()

on RoundStart() {
  pointTeam = ""
  capTeam = ""
  capAmount = 0
}

@label("Team Bar") chip {
  // Team Percentage
  let totalOnPoint = numRed + numBlue
  let pointPercent = (numRed + 0.0) / totalOnPoint
  let pointScaled = (pointPercent * progLen) | 0
  let redBar = progress.Substring(0, pointScaled)
  let bluBar = progress.Substring(0, progLen - pointScaled)
  let standColor = if totalOnPoint then "00f" else "fff"
  let players = '<icon>users</>  <color="f00">${redBar}</><color="${standColor}">${bluBar}</>'
}

@label("Capture Bar") chip {
  // Capture Progress
  let capTotal = 20
  var capAmount: float = 0.0
  let timePercent = ((capAmount + 0.0) / capTotal * progLen) | 0
  let capBar = progress.Substring(0, timePercent)
  let uncapBar = progress.Substring(0, progLen - timePercent)

  let capColor = teamLookup.get(exec = Union(init, Change(capTeam)), capTeam.Value)
  let clock = '<icon>clock</>   <color="${capColor}">${capBar}</><color="fff">${uncapBar}</>'
}

@label("Point Label") chip {
  let pointColor = teamLookup.get(exec = Union(init, Change(pointTeam)), pointTeam.Value)
  let point = '<size="60"><color="${pointColor}">${pointName}</></>'
}

@label("Capture Tick") chip on Clock(interval = 0.25) {
  let redCap = numRed > numBlue
  let targetTeam = if redCap then "red" else "blue"
  if totalOnPoint && numRed != numBlue {
    let delta = abs((numRed - numBlue + 0.0) / totalOnPoint)

    // If the majority team is different than the current capture team, decrease the amount
    if targetTeam != capTeam && capAmount > 0 {
      capAmount -= delta

      // Wipe cap team
      if capAmount == 0 {
        capTeam = ""
      }
      return
    }

    // If the team is already captured... do nothing
    if targetTeam == pointTeam {
      return
    }

    // If nobody is capturing, start capturing
    if capTeam == "" {
      capTeam = targetTeam
    }

    // If the capture is less than complete, increment it
    if capAmount < capTotal {
      capAmount += delta
    } else {
      pointTeam = capTeam
      capAmount = 0
      capTeam = ""
    }

  } else if !totalOnPoint {
    // If nobody is on point, lower the point value
    if capAmount > 0 {
      capAmount -= min(2, capAmount)
    }
    // Wipe cap team
    if capAmount == 0 {
      capTeam = ""
    }
  }
}

@right out status: string = "${point}\n\n${clock}\n${players}"
@right out captured: bool = pointTeam.Value != ""
@right out pointProgress = pointPercent
@right out pointTeam = pointTeam.Value
@right out pointColor = pointColor.Value
@right out capturing = capAmount.Value > 0
@right out captureProgress = (capAmount.Value + 0.0) / capTotal
@right out numOnRed = numRed
@right out numOnBlue = numBlue
