using Microsoft.EntityFrameworkCore.Migrations;

#nullable disable

namespace Palier.Infrastructure.Persistence.Migrations;

/// <inheritdoc />
public partial class _20261227204207_PhotoCredits : Migration
{
    /// <inheritdoc />
    protected override void Up(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.AddColumn<string>(
            name: "picture_credit",
            schema: "palier",
            table: "exercises",
            type: "character varying(300)",
            maxLength: 300,
            nullable: true);

        migrationBuilder.AddColumn<string>(
            name: "picture_page",
            schema: "palier",
            table: "exercises",
            type: "character varying(500)",
            maxLength: 500,
            nullable: true);
    }

    /// <inheritdoc />
    protected override void Down(MigrationBuilder migrationBuilder)
    {
        migrationBuilder.DropColumn(
            name: "picture_credit",
            schema: "palier",
            table: "exercises");

        migrationBuilder.DropColumn(
            name: "picture_page",
            schema: "palier",
            table: "exercises");
    }
}
