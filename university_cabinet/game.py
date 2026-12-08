from flask import Blueprint, render_template
game_bp = Blueprint("game", __name__, url_prefix="/game")
@game_bp.route("/")
def play():
    return render_template("mini_game.html")